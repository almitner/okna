import AppKit
import ApplicationServices

struct Window {
    let element: AXUIElement

    static func focused(in process: NSRunningApplication?) -> Window? {
        guard let process else { return nil }
        let app = AXUIElementCreateApplication(process.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 0.35)
        let application = Window(element: app)
        let focused = application.relatedElement(kAXFocusedWindowAttribute)
        let window: Window
        if let focused {
            window = focused
        } else {
            // A selected Finder row can retain focus during status-menu tracking.
            guard let control = application.relatedElement(kAXFocusedUIElementAttribute),
                  let owner = control.relatedElement(kAXWindowAttribute) else { return nil }
            window = owner
        }
        let element = window.element
        var pid: pid_t = 0
        guard AXUIElementGetPid(element, &pid) == .success, pid == process.processIdentifier else { return nil }
        guard window.read(kAXRoleAttribute) as? String == kAXWindowRole else { return nil }
        var movable = DarwinBoolean(false)
        guard AXUIElementIsAttributeSettable(element, kAXPositionAttribute as CFString, &movable) == .success,
              movable.boolValue else { return nil }
        return window
    }

    private func relatedElement(_ key: String) -> Window? {
        guard let value = read(key), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        let item = value as! AXUIElement
        AXUIElementSetMessagingTimeout(item, 0.35)
        return Window(element: item)
    }

    var availableForMenu: Bool {
        read(kAXMinimizedAttribute) as? Bool != true && frame() != nil
    }

    var title: String? { read(kAXTitleAttribute) as? String }

    private func read(_ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else { return nil }
        return value
    }

    var fullscreen: Bool { read("AXFullScreen") as? Bool ?? false }

    func frame() -> CGRect? {
        guard let pos = read(kAXPositionAttribute), let size = read(kAXSizeAttribute),
              CFGetTypeID(pos) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero, dimensions = CGSize.zero
        guard AXValueGetValue(pos as! AXValue, .cgPoint, &point),
              AXValueGetValue(size as! AXValue, .cgSize, &dimensions) else { return nil }
        let rect = CGRect(origin: point, size: dimensions)
        return rect.isValidWindowFrame ? rect : nil
    }

    @discardableResult
    private func position(_ point: CGPoint) -> Bool {
        var point = point
        guard let value = AXValueCreate(.cgPoint, &point) else { return false }
        return AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, value) == .success
    }

    @discardableResult
    private func resize(_ size: CGSize) -> Bool {
        var size = size
        guard let value = AXValueCreate(.cgSize, &size) else { return false }
        return AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, value) == .success
    }

    func apply(_ dest: CGRect, current: CGRect) -> CGRect? {
        let changesSize = current.size != dest.size
        var canResize = DarwinBoolean(false)
        if changesSize { AXUIElementIsAttributeSettable(element, kAXSizeAttribute as CFString, &canResize) }
        // Move to the destination display before expanding past the source display's bounds.
        if changesSize && canResize.boolValue && (current.width > dest.width || current.height > dest.height) {
            resize(CGSize(width: min(current.width,dest.width), height: min(current.height,dest.height)))
        }
        if current.origin != dest.origin { position(dest.origin) }
        if changesSize && canResize.boolValue {
            resize(dest.size)
            if let applied = frame(), abs(applied.minX-dest.minX) > 2 || abs(applied.minY-dest.minY) > 2 {
                position(dest.origin)
            }
        }
        return Self.confirmFrame(after: current, read: frame) {
            Thread.sleep(forTimeInterval: 0.02)
        }
    }

    static func confirmFrame(after original: CGRect, read: () -> CGRect?, wait: () -> Void) -> CGRect? {
        var observed = read()
        for _ in 0..<5 {
            if let observed, observed != original { break }
            wait()
            observed = read()
        }
        return observed
    }
}

// A menu-bar click on the other display can give the Finder desktop focus.
struct MenuTarget {
    let processID: pid_t
    let window: Window

    func validated(for activePID: pid_t?, available: (Window) -> Bool = { $0.availableForMenu }) -> Window? {
        guard activePID == processID, available(window) else { return nil }
        return window
    }
}

// Menu tracking can finish before AppKit dispatches the selected action.
struct MenuCommand {
    let command: Command
    let window: Window

    func run(_ perform: (Command, Window?) -> Void) {
        perform(command, window)
    }
}

private struct History {
    var element: AXUIElement
    var moves = Moves()
}

final class WindowController {
    // Bounded, in-memory history. The most recently used window is last.
    private var histories: [History] = []

    func perform(_ command: Command, on window: Window?) -> String? {
        guard let win = window, let current = win.frame() else { return localized("Select a regular app window.", "Выберите обычное окно приложения.") }
        guard !win.fullscreen else { return localized("Exit full screen first.", "Сначала выйдите из полноэкранного режима.") }
        let screens = NSScreen.screens
        guard let primary = screens.first else { return localized("No displays available.", "Нет доступных экранов.") }
        func axFrame(_ rect: CGRect) -> CGRect {
            CGRect(x: rect.minX, y: primary.frame.maxY-rect.maxY, width: rect.width, height: rect.height)
        }
        let displays = screens.map { screen in
            let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
            let uuid = number.flatMap { CGDisplayCreateUUIDFromDisplayID($0.uint32Value)?.takeRetainedValue() }
            let id = uuid.map { CFUUIDCreateString(nil, $0) as String }
            return Display(id: id, frame: axFrame(screen.frame), work: axFrame(screen.visibleFrame),
                           number: number?.uint32Value)
        }
        let index = histories.firstIndex { CFEqual($0.element,win.element) }
        var history = index.map { histories[$0] } ?? History(element: win.element)
        let message = history.moves.perform(command, current: current, displays: displays) {
            win.apply($0, current: current)
        }
        if let index { histories.remove(at: index) }
        if history.moves.isEmpty { return message }
        histories.append(history)
        if histories.count > 32 { histories.removeFirst() }
        return message
    }
}
