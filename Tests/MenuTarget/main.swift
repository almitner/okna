import ApplicationServices

// Distinct AX references stand in for windows. No access to other apps is required.
let finder = Window(element: AXUIElementCreateApplication(101))
let gpt = Window(element: AXUIElementCreateApplication(202))
var focusedWindow = finder
let row = MenuCommand(command: .nextDisplay, window: focusedWindow)
focusedWindow = gpt
var calls = 0
row.run { command, target in
    precondition(command == .nextDisplay)
    precondition(CFEqual(target!.element, finder.element))
    precondition(!CFEqual(target!.element, focusedWindow.element))
    calls += 1
}
precondition(calls == 1)
precondition(WindowController().perform(.nextDisplay, on: nil) != nil)
print("Проверка привязки команды меню к исходному окну прошла.")

let initial = CGRect(x: 40, y: 50, width: 400, height: 300)
let moved = initial.offsetBy(dx: 1920, dy: 0)
var observations: [CGRect?] = [initial, nil, moved]
var waits = 0
let confirmed = Window.confirmFrame(after: initial, read: { observations.removeFirst() }, wait: { waits += 1 })
precondition(confirmed == moved && waits == 2)
waits = 0
let unchanged = Window.confirmFrame(after: initial, read: { initial }, wait: { waits += 1 })
precondition(unchanged == initial && waits == 5)

let lastTarget = MenuTarget(processID: 101, window: finder)
precondition(lastTarget.validated(for: 101, available: { _ in true }) != nil)
precondition(lastTarget.validated(for: 202, available: { _ in true }) == nil)
precondition(lastTarget.validated(for: nil, available: { _ in true }) == nil)
precondition(lastTarget.validated(for: 101, available: { _ in false }) == nil)

for _ in 0..<4 {
    let repeated = lastTarget.validated(for: 101, available: { _ in true })
    precondition(CFEqual(repeated!.element, finder.element))
}
