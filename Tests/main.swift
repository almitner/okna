import Foundation
import CoreGraphics

func screen(_ id: UInt32, _ x: Int, _ y: Int, width: Int = 1200, height: Int = 900) -> Display {
    let frame = CGRect(x: x, y: y, width: width, height: height)
    let work = CGRect(x: x, y: y + 24, width: width, height: height - 24)
    return Display(id: String(id), frame: frame, work: work)
}

struct WindowFixture {
    var rect: CGRect
    var displays: [Display]
    var moves = Moves()

    // Simulate a write whose final AX geometry read times out.
    mutating func unconfirmed(_ command: Command, applied: Bool) -> String? {
        moves.perform(command, current: rect, displays: displays) { target in
            if applied { rect = target }
            return nil
        }
    }

    mutating func run(_ command: Command, applying: (CGRect) -> CGRect = { $0 }) -> String? {
        moves.perform(command, current: rect, displays: displays) { target in
            rect = applying(target)
            return rect
        }
    }
}

let primary = screen(1, 0, 0)
let start = CGRect(x: 120, y: 100, width: 1000, height: 740)
for secondary in [screen(2, -800, 150, width: 800, height: 600),
                  screen(2, 1200, -90, width: 800, height: 600),
                  screen(2, 80, -600, width: 800, height: 600),
                  screen(2, -80, 900, width: 800, height: 600)] {
    var window = WindowFixture(rect: start, displays: [primary, secondary])
    precondition(window.run(.nextDisplay) == nil && window.rect == secondary.work)
    precondition(window.run(.undo) == nil && window.rect == start)
    precondition(window.run(.redo) == nil && window.rect == secondary.work)
    precondition(window.run(.previousDisplay) == nil && primary.work.contains(window.rect))
}

let right = screen(2, 1200, 0)
var switched = WindowFixture(rect: start, displays: [primary, right])
precondition(switched.run(.nextDisplay) == nil)
switched.displays = [screen(2, 0, 0), screen(1, -1200, 0)]
switched.rect = switched.rect.offsetBy(dx: -1200, dy: 0)
precondition(switched.run(.undo) == nil && switched.rect == start.offsetBy(dx: -1200, dy: 0))
precondition(switched.run(.redo) == nil && switched.rect == start)
switched.displays.removeLast()
precondition(switched.run(.undo) == nil && switched.displays[0].work.contains(switched.rect))
precondition(switched.run(.nextDisplay) != nil)

var retry = WindowFixture(rect: start, displays: [primary, screen(2, 1200, 0, width: 800, height: 600)])
precondition(retry.run(.nextDisplay) == nil)
let moved = retry.rect
precondition(retry.run(.undo) { CGRect(origin: moved.origin, size: $0.size) } != nil)
precondition(retry.run(.undo) == nil && retry.rect == start)
precondition(retry.run(.redo) { CGRect(origin: start.origin, size: $0.size) } != nil)
precondition(retry.run(.redo) == nil && retry.rect == moved)
precondition(retry.run(.undo) == nil && retry.rect == start)
precondition(retry.run(.center) == nil && retry.run(.redo) != nil)

for clipped in [CGRect(x: 100, y: 1, width: 500, height: 400),
                CGRect(x: 1184, y: 60, width: 500, height: 400)] {
    var window = WindowFixture(rect: clipped, displays: [primary])
    precondition(window.run(.center) == nil)
    precondition(window.run(.undo) == nil && primary.work.contains(window.rect))
}
let visible = CGRect(x: 1168, y: 12, width: 500, height: 400)
precondition(Layout.reachable(visible, on: primary, visibleOn: [primary]) == visible)
var uncertain = WindowFixture(rect: start, displays: [primary, right])
precondition(uncertain.unconfirmed(.nextDisplay, applied: true) != nil && !uncertain.moves.isEmpty)
let onRight = uncertain.rect
precondition(uncertain.run(.undo) == nil && uncertain.rect == start)
// A failed write must preserve the remaining redo entry.
precondition(uncertain.unconfirmed(.center, applied: false) != nil)
precondition(uncertain.run(.redo) == nil && uncertain.rect == onRight)
// A successful undo/redo whose confirmation timed out still supports reversing direction.
precondition(uncertain.unconfirmed(.undo, applied: true) != nil)
precondition(uncertain.run(.redo) == nil && uncertain.rect == onRight)
precondition(uncertain.run(.undo) == nil && uncertain.rect == start)
precondition(uncertain.unconfirmed(.redo, applied: true) != nil)
precondition(uncertain.run(.undo) == nil && uncertain.rect == start)
precondition(uncertain.unconfirmed(.redo, applied: false) != nil)
precondition(uncertain.run(.redo) == nil && uncertain.rect == onRight)
precondition(uncertain.unconfirmed(.undo, applied: true) != nil)
precondition(uncertain.run(.undo) == nil && uncertain.rect == start)
precondition(uncertain.run(.undo) != nil)

let anonymous = Display(id: nil, frame: primary.frame, work: primary.work)
var unidentified = WindowFixture(rect: start, displays: [anonymous, right])
precondition(unidentified.run(.nextDisplay) == nil)
precondition(unidentified.run(.undo) == nil && unidentified.rect == start)
let shifted = screen(1, -1200, 0)
var numbered = WindowFixture(rect: start, displays: [
    Display(id: nil, frame: primary.frame, work: primary.work, number: 42), right])
precondition(numbered.run(.nextDisplay) == nil)
numbered.displays = [screen(2, 0, 0), Display(id: nil, frame: shifted.frame, work: shifted.work, number: 42)]
numbered.rect = numbered.rect.offsetBy(dx: -1200, dy: 0)
precondition(numbered.run(.undo) == nil && numbered.rect == start.offsetBy(dx: -1200, dy: 0))

var partial = WindowFixture(rect: start, displays: [primary])
precondition(partial.run(.left) { CGRect(origin: $0.origin, size: start.size) } != nil)
precondition(partial.run(.undo) == nil && partial.rect == start)
let oversized = CGRect(x: 100, y: 100, width: 1400, height: 1300)
var large = WindowFixture(rect: oversized, displays: [primary])
precondition(large.run(.center) == nil && large.rect.origin == primary.work.origin)
precondition(large.rect.size == oversized.size)
precondition(large.run(.undo) == nil && large.rect == oversized)

for size in [CGSize(width: CGFloat.infinity, height: 200),
             CGSize(width: 200, height: CGFloat.nan), CGSize(width: -1, height: 200)] {
    var history = Moves()
    let invalid = CGRect(origin: .zero, size: size)
    precondition(history.perform(.center, current: invalid, displays: [primary]) { _ in
        preconditionFailure("Invalid frame reached the AX writer")
    } != nil && history.isEmpty)
}
print("Проверки переноса, отмены, повтора, обработки ошибок и доступности заголовка прошли.")

precondition(MenuLanguage(preferredLanguages: ["ru-RU", "en"]) == .russian)
precondition(MenuLanguage(preferredLanguages: ["de-DE", "ru"]) == .english)
precondition(MenuLanguage(preferredLanguages: ["en-US"]) == .english)
precondition(MenuLanguage(preferredLanguages: []) == .english)
