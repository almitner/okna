import AppKit
import ApplicationServices
import OSLog

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let controller = WindowController()
    private let hotKeys = HotKeys()
    private var hotKeyAccess = HotKeyAccess()
    private var accessTimer: Timer?
    private let menu = NSMenu()
    private var status: NSStatusItem!
    private var lastCommandTarget: MenuTarget?
    private var lastMessage: String?
    private let log = Logger(subsystem: "local.okna.windowmanager", category: "Menu")

    func applicationDidFinishLaunching(_ notification: Notification) {
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let image = NSImage(systemSymbolName: "macwindow.on.rectangle", accessibilityDescription: localized("Okna", "Окна"))
        if let image { status.button?.image = image } else { status.button?.title = "▣" }
        status.button?.toolTip = localized("Okna", "Окна")
        menu.autoenablesItems = false
        status.button?.target = self
        status.button?.action = #selector(openMenu(_:))
        status.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
        hotKeys.run = { [weak self] cmd in
            self?.perform(cmd, on: Window.focused(in: NSWorkspace.shared.frontmostApplication))
        }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(applicationChanged(_:)),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)
        if !syncAccess() { requestAccess() }
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            guard let self, self.syncAccess() else { return }
            self.hotKeys.retryUnavailable()
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        accessTimer = timer
    }

    func applicationWillTerminate(_ notification: Notification) {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        accessTimer?.invalidate()
        hotKeys.stop()
    }

    @objc private func applicationChanged(_ notification: Notification) {
        let active = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        if active?.processIdentifier != lastCommandTarget?.processID { lastCommandTarget = nil }
    }

    @discardableResult
    private func syncAccess(retry: Bool = false) -> Bool {
        let trusted = AXIsProcessTrusted()
        if !trusted { lastCommandTarget = nil }
        hotKeyAccess.update(trusted: trusted, retry: retry, register: hotKeys.register, stop: hotKeys.stop)
        return trusted
    }

    @objc private func openMenu(_ button: NSStatusBarButton) {
        let app = NSWorkspace.shared.frontmostApplication
        let trusted = syncAccess()
        let focused = trusted ? Window.focused(in: app) : nil
        let window = trusted ? (focused ?? lastCommandTarget?.validated(for: app?.processIdentifier)) : nil
        if let previous = lastCommandTarget,
           window.map({ CFEqual($0.element, previous.window.element) }) != true {
            lastCommandTarget = nil
        }
        log.info("Menu opened: trusted=\(trusted), hasWindow=\(window != nil)")
        populateMenu(trusted: trusted, menuWindow: window, menuAppName: app?.localizedName)
        let edge = button.isFlipped ? button.bounds.maxY : button.bounds.minY
        menu.popUp(positioning: nil, at: NSPoint(x: button.bounds.minX, y: edge), in: button)
    }

    private func perform(_ cmd: Command, on window: Window?) {
        guard syncAccess() else {
            lastMessage = localized("Allow Accessibility access to manage windows.", "macOS не предоставила доступ к управлению окнами.")
            log.notice("Command blocked by Accessibility")
            return
        }
        lastMessage = controller.perform(cmd, on: window)
        if lastMessage == nil, let window {
            var pid: pid_t = 0
            if AXUIElementGetPid(window.element, &pid) == .success {
                lastCommandTarget = MenuTarget(processID: pid, window: window)
            }
        }
        log.info("Command \(cmd.rawValue) result: \(self.lastMessage ?? "OK", privacy: .public)")
        status.button?.toolTip = lastMessage ?? localized("Okna", "Окна")
        if lastMessage != nil { NSSound.beep() }
    }

    @objc private func requestAccess() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    @objc private func showAccess() {
        requestAccess()
        if let url = URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func retry() { syncAccess(retry: true); lastMessage = nil }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func choose(_ sender: NSMenuItem) {
        guard let selection = sender.representedObject as? MenuCommand else { return }
        DispatchQueue.main.async { [self] in
            selection.run(perform)
        }
    }

    @discardableResult
    private func item(_ title: String, _ action: Selector? = nil) -> NSMenuItem {
        let row = NSMenuItem(title: title, action: action, keyEquivalent: "")
        row.target = self
        row.isEnabled = action != nil
        menu.addItem(row)
        return row
    }

    private func populateMenu(trusted: Bool, menuWindow: Window?, menuAppName: String?) {
        menu.removeAllItems()
        if !trusted { item(localized("Allow Window Management…", "Разрешить управление окнами…"), #selector(showAccess)); menu.addItem(.separator()) }
        if let lastMessage { item(String(format: localized("Last command: %@", "Последняя команда: %@"), lastMessage)); menu.addItem(.separator()) }
        if !hotKeys.unavailable.isEmpty {
            item(String(format: localized("Unavailable shortcuts: %@", "Недоступные сочетания: %@"), hotKeys.unavailable.map(\.label).joined(separator: ", ")))
            item(localized("Check Shortcuts Again", "Проверить сочетания снова"), #selector(retry))
            menu.addItem(.separator())
        }
        if trusted {
            if let menuWindow, let name = menuAppName {
                if let title = menuWindow.title, !title.isEmpty {
                    item(name + " — " + String(title.prefix(80)))
                } else {
                    item(String(format: localized("Window from %@", "Окно приложения «%@»"), name))
                }
            } else { item(localized("Select a window and reopen the menu.", "Выберите окно и откройте меню снова.")) }
        }
        for s in shortcuts {
            if [.left,.upperLeft,.center,.nextThird,.undo].contains(s.command) { menu.addItem(.separator()) }
            let row = item(s.title + "    " + s.label, #selector(choose(_:)))
            row.representedObject = menuWindow.map { MenuCommand(command: s.command, window: $0) }
            row.isEnabled = trusted && menuWindow != nil
        }
        menu.addItem(.separator())
        item(localized("Quit Okna", "Завершить «Окна»"), #selector(quit))
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
