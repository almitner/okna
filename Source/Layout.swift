import Foundation
import CoreGraphics

enum Command: Int, CaseIterable {
    case left, right, top, bottom, upperLeft, upperRight, lowerLeft, lowerRight
    case center, fill, nextDisplay, previousDisplay, nextThird, previousThird
    case larger, smaller, undo, redo
}

struct Display {
    let id: String?
    let frame: CGRect
    let work: CGRect
    var number: UInt32? = nil
}

extension CGRect {
    var isValidWindowFrame: Bool {
        origin.x.isFinite && origin.y.isFinite &&
        size.width.isFinite && size.height.isFinite && size.width > 0 && size.height > 0 &&
        (origin.x + size.width).isFinite && (origin.y + size.height).isFinite
    }

    func near(_ other: CGRect) -> Bool {
        abs(minX - other.minX) <= 2 && abs(minY - other.minY) <= 2 &&
        abs(width - other.width) <= 2 && abs(height - other.height) <= 2
    }
    var area: CGFloat { isNull ? 0 : width * height }
}

enum Layout {
    static func display(for rect: CGRect, in displays: [Display]) -> Display? {
        displays.max {
            rect.intersection($0.frame).area < rect.intersection($1.frame).area
        }
    }

    static func reachable(_ rect: CGRect, on display: Display, visibleOn displays: [Display]) -> CGRect {
        let titleArea = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: min(rect.height, 24))
        if displays.contains(where: {
            let visible = titleArea.intersection($0.work)
            return !visible.isNull && visible.width >= min(rect.width, 32) && visible.height >= min(rect.height, 12)
        }) { return rect }
        let work = display.work
        let size = CGSize(width: min(rect.width, work.width), height: min(rect.height, work.height))
        return CGRect(x: min(max(rect.minX, work.minX), work.maxX - size.width),
                      y: min(max(rect.minY, work.minY), work.maxY - size.height),
                      width: size.width, height: size.height)
    }

    static func target(_ command: Command, window w: CGRect, displays: [Display]) -> CGRect? {
        let screens = displays.sorted {
            ($0.frame.minX, $0.frame.minY) < ($1.frame.minX, $1.frame.minY)
        }
        guard let i = screens.indices.max(by: {
            w.intersection(screens[$0].frame).area < w.intersection(screens[$1].frame).area
        }) else { return nil }
        let area = screens[i].work
        func tile(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect {
            let left = (area.minX + x * area.width).rounded()
            let top = (area.minY + y * area.height).rounded()
            let right = (area.minX + (x + width) * area.width).rounded()
            let bottom = (area.minY + (y + height) * area.height).rounded()
            return CGRect(x: left, y: top, width: right - left, height: bottom - top)
        }
        switch command {
        case .nextDisplay, .previousDisplay:
            guard screens.count > 1 else { return nil }
            let j = (i + (command == .nextDisplay ? 1 : -1) + screens.count) % screens.count
            let dest = screens[j].work
            let width = min(w.width, dest.width), height = min(w.height, dest.height)
            func fraction(_ offset: CGFloat, _ room: CGFloat) -> CGFloat {
                room > 0 ? min(1, max(0, offset / room)) : 0
            }
            return CGRect(x: dest.minX + ((dest.width-width)*fraction(w.minX-area.minX, area.width-w.width)).rounded(),
                          y: dest.minY + ((dest.height-height)*fraction(w.minY-area.minY, area.height-w.height)).rounded(),
                          width: width, height: height)
        case .fill: return area
        case .center:
            return CGRect(x: max(area.minX, (area.midX-w.width/2).rounded()),
                          y: max(area.minY, (area.midY-w.height/2).rounded()),
                          width: w.width, height: w.height)
        case .nextThird, .previousThird:
            let third: CGFloat = 1/3
            let zones = (0..<3).map { tile(CGFloat($0)*third, 0, third, 1) } +
                        (0..<3).map { tile(0, CGFloat($0)*third, 1, third) }
            let forward = command == .nextThird
            guard let index = zones.firstIndex(where: { w.near($0) }) else { return forward ? zones.first : zones.last }
            return zones[(index + (forward ? 1 : -1) + zones.count) % zones.count]
        case .larger, .smaller:
            let step: CGFloat = command == .larger ? 1 : -1
            let width = min(area.width, max(min(80, w.width), (w.width + step*area.width/12).rounded()))
            let height = min(area.height, max(min(60, w.height), (w.height + step*area.height/12).rounded()))
            func origin(_ oldMin: CGFloat, _ oldMax: CGFloat, _ start: CGFloat, _ end: CGFloat, _ length: CGFloat) -> CGFloat {
                if abs(oldMin-start) <= 2 { return start }
                if abs(oldMax-end) <= 2 { return end-length }
                return min(end-length, max(start, ((oldMin+oldMax-length)/2).rounded()))
            }
            return CGRect(x: origin(w.minX,w.maxX,area.minX,area.maxX,width), y: origin(w.minY,w.maxY,area.minY,area.maxY,height),
                          width: width, height: height)
        case .undo, .redo: return nil
        default:
            let fractions: [CGFloat] = [0.5, 1.0 / 3.0, 2.0 / 3.0]
            let zones = fractions.map { f in
                switch command {
                case .left: return tile(0,0,f,1)
                case .right: return tile(1-f,0,f,1)
                case .top: return tile(0,0,1,f)
                case .bottom: return tile(0,1-f,1,f)
                case .upperLeft: return tile(0,0,f,0.5)
                case .upperRight: return tile(1-f,0,f,0.5)
                case .lowerLeft: return tile(0,0.5,f,0.5)
                default: return tile(1-f,0.5,f,0.5)
                }
            }
            if let index = zones.firstIndex(where: { w.near($0) }) { return zones[(index+1) % zones.count] }
            return zones[0]
        }
    }
}

private struct SavedFrame {
    let display: Display
    let rect: CGRect

    func originalDisplay(in displays: [Display]) -> Display? {
        if let id = display.id, let match = displays.first(where: { $0.id == id }) { return match }
        // Only use weaker identifiers when at least one UUID is unavailable.
        let candidates = displays.filter { display.id == nil || $0.id == nil }
        if let number = display.number, let match = candidates.first(where: { $0.number == number }) {
            return match
        }
        return candidates.first { $0.frame == display.frame && (display.number == nil || $0.number == nil) }
    }

    func translated(to destination: Display) -> CGRect {
        rect.offsetBy(dx: destination.work.minX - display.work.minX, dy: destination.work.minY - display.work.minY)
    }

    func restore(from current: CGRect, displays: [Display]) -> CGRect? {
        let original = originalDisplay(in: displays)
        guard let destination = original ?? Layout.display(for: current, in: displays) else { return nil }
        return Layout.reachable(translated(to: destination), on: destination,
                                visibleOn: original == nil ? [destination] : displays)
    }
}

struct Moves {
    private var past: [SavedFrame] = []
    private var future: [SavedFrame] = []
    // An AX write can succeed even when its final read times out.
    private var unconfirmed: (command: Command, before: SavedFrame)?
    var isEmpty: Bool { past.isEmpty && future.isEmpty && unconfirmed == nil }

    // A retry must preserve the geometry from before the first partial restore.
    private var pending: (command: Command, before: SavedFrame)?

    private mutating func recordMove(from before: SavedFrame) {
        past.append(before)
        if past.count > 32 { past.removeFirst() }
        future.removeAll()
        pending = nil
    }

    private mutating func finishRestore(_ command: Command, inverse: SavedFrame) {
        if command == .undo {
            past.removeLast()
            future.append(inverse)
        } else {
            future.removeLast()
            past.append(inverse)
        }
        pending = nil
    }

    mutating func perform(_ command: Command, current: CGRect, displays: [Display],
                          apply: (CGRect) -> CGRect?) -> String? {
        guard current.isValidWindowFrame else { return localized("Could not read the window size.", "Не удалось прочитать размеры окна.") }
        guard let display = Layout.display(for: current, in: displays) else { return localized("No displays available.", "Нет доступных экранов.") }
        if let previous = unconfirmed {
            unconfirmed = nil
            if previous.command == .undo || previous.command == .redo {
                let saved = previous.command == .undo ? past.last : future.last
                if let target = saved?.restore(from: current, displays: displays), current.near(target) {
                    finishRestore(previous.command, inverse: previous.before)
                    if previous.command == command { return nil }
                }
            } else {
                let original = previous.before.originalDisplay(in: displays)
                let oldFrame = original.map { previous.before.translated(to: $0) } ?? previous.before.rect
                if !current.equalTo(oldFrame) { recordMove(from: previous.before) }
            }
        }
        let before = SavedFrame(display: display, rect: current)
        if command == .undo || command == .redo {
            let saved = command == .undo ? past.last : future.last
            guard let target = saved?.restore(from: current, displays: displays) else {
                return localized("No move history for this window.", "История этого окна пуста.")
            }
            let inverse = pending.flatMap { $0.command == command ? $0.before : nil } ?? before
            let actual = current.equalTo(target) ? current : apply(target)
            guard let actual, actual.near(target) else {
                if actual == nil { unconfirmed = (command, inverse) }
                if actual == nil || actual != current { pending = (command, inverse) }
                return localized("Could not restore the window position and size. Try the command again.", "Не удалось восстановить положение и размер окна. Можно повторить команду.")
            }
            finishRestore(command, inverse: inverse)
        } else {
            guard let target = Layout.target(command, window: current, displays: displays) else {
                return localized("Connect another display to move the window.", "Для переноса подключите ещё один экран.")
            }
            if current.equalTo(target) { return nil }
            guard let actual = apply(target) else {
                unconfirmed = (command, before)
                return localized("Could not verify the result. If the window changed, use Undo Move to restore it.", "Не удалось проверить результат команды. Если окно изменилось, его можно вернуть отменой.")
            }
            guard !actual.equalTo(current) else {
                return localized("Could not move or resize the window.", "Не удалось изменить положение или размер окна.")
            }
            recordMove(from: before)
            if (command == .nextDisplay || command == .previousDisplay),
               Layout.display(for: actual, in: displays)?.frame != Layout.display(for: target, in: displays)?.frame {
                return localized("The window did not reach the selected display. You can undo this change.", "Окно не попало на выбранный экран. Изменение можно отменить.")
            }
            if !actual.near(target) {
                return localized("The window only partially moved or resized. You can undo this change.", "Положение или размер окна изменились лишь частично. Изменение можно отменить.")
            }
        }
        return nil
    }
}
