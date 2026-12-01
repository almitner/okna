import Carbon
import Foundation

struct Shortcut {
    let command: Command
    let title: String
    let key: Int
    let modifiers: Int
    let label: String

    init(_ command: Command, _ title: String, _ key: Int, _ modifiers: Int, _ label: String) {
        self.command = command
        self.title = title
        self.key = key
        self.modifiers = modifiers
        self.label = label
    }
}

let shortcuts: [Shortcut] = [
    Shortcut(.nextDisplay,"Следующий экран",kVK_UpArrow,controlKey|optionKey|cmdKey,"⌃⌥⌘↑"),
    Shortcut(.previousDisplay,"Предыдущий экран",kVK_DownArrow,controlKey|optionKey|cmdKey,"⌃⌥⌘↓"),
    Shortcut(.left,"Левая половина",kVK_LeftArrow,optionKey|cmdKey,"⌥⌘←"),
    Shortcut(.right,"Правая половина",kVK_RightArrow,optionKey|cmdKey,"⌥⌘→"),
    Shortcut(.top,"Верхняя половина",kVK_UpArrow,optionKey|cmdKey,"⌥⌘↑"),
    Shortcut(.bottom,"Нижняя половина",kVK_DownArrow,optionKey|cmdKey,"⌥⌘↓"),
    Shortcut(.upperLeft,"Верхний левый угол",kVK_LeftArrow,controlKey|cmdKey,"⌃⌘←"),
    Shortcut(.upperRight,"Верхний правый угол",kVK_RightArrow,controlKey|cmdKey,"⌃⌘→"),
    Shortcut(.lowerLeft,"Нижний левый угол",kVK_LeftArrow,controlKey|shiftKey|cmdKey,"⌃⇧⌘←"),
    Shortcut(.lowerRight,"Нижний правый угол",kVK_RightArrow,controlKey|shiftKey|cmdKey,"⌃⇧⌘→"),
    Shortcut(.center,"По центру",kVK_ANSI_C,optionKey|cmdKey,"⌥⌘C"),
    Shortcut(.fill,"На всю рабочую область",kVK_ANSI_F,optionKey|cmdKey,"⌥⌘F"),
    Shortcut(.nextThird,"Следующая треть",kVK_RightArrow,controlKey|optionKey,"⌃⌥→"),
    Shortcut(.previousThird,"Предыдущая треть",kVK_LeftArrow,controlKey|optionKey,"⌃⌥←"),
    Shortcut(.larger,"Увеличить",kVK_RightArrow,controlKey|optionKey|shiftKey,"⌃⌥⇧→"),
    Shortcut(.smaller,"Уменьшить",kVK_LeftArrow,controlKey|optionKey|shiftKey,"⌃⌥⇧←"),
    Shortcut(.undo,"Отменить перемещение",kVK_ANSI_Z,optionKey|cmdKey,"⌥⌘Z"),
    Shortcut(.redo,"Повторить перемещение",kVK_ANSI_Z,optionKey|shiftKey|cmdKey,"⌥⇧⌘Z")
]

private let signature: OSType = 0x4F4B4E41 // OKNA

struct HotKeyAccess {
    private var enabled = false

    mutating func update(trusted: Bool, retry: Bool = false, register: () -> Void, stop: () -> Void) {
        guard trusted != enabled || (trusted && retry) else { return }
        enabled = trusted
        if trusted { register() } else { stop() }
    }
}

final class HotKeys {
    var run: ((Command) -> Void)?
    private var registrations: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?
    private(set) var unavailable: [Shortcut] = []

    func register() {
        stop()
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let context, let event else { return OSStatus(eventNotHandledErr) }
            var key = EventHotKeyID()
            let result = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &key)
            guard result == noErr, key.signature == signature, let command = Command(rawValue: Int(key.id)) else {
                return OSStatus(eventNotHandledErr)
            }
            Unmanaged<HotKeys>.fromOpaque(context).takeUnretainedValue().run?(command)
            return noErr
        }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), &handler)
        guard status == noErr else { unavailable = shortcuts; return }
        register(shortcuts)
    }

    // A competing app may have released a shortcut since launch.
    func retryUnavailable() {
        guard !unavailable.isEmpty else { return }
        guard handler != nil else { register(); return }
        let pending = unavailable
        unavailable.removeAll()
        register(pending)
    }

    private func register(_ pending: [Shortcut]) {
        for s in pending {
            var ref: EventHotKeyRef?
            let key = EventHotKeyID(signature: signature, id: UInt32(s.command.rawValue))
            let result = RegisterEventHotKey(UInt32(s.key), UInt32(s.modifiers), key, GetApplicationEventTarget(), 0, &ref)
            if result == noErr, let ref { registrations.append(ref) } else { unavailable.append(s) }
        }
    }

    func stop() {
        unavailable.removeAll()
        for ref in registrations { UnregisterEventHotKey(ref) }
        registrations.removeAll()
        if let handler { RemoveEventHandler(handler); self.handler = nil }
    }
}
