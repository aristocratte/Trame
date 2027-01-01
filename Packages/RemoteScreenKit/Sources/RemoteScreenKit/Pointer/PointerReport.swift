/// Where the pointer is and what is pressed on it, as the machine is told.
struct PointerReport: Equatable, Sendable {
    enum Place: Equatable, Sendable {
        /// A pixel of the picture.
        case at(x: Int, y: Int)
        /// How far it went, for a machine that only knows a mouse.
        case by(x: Int, y: Int)
    }

    var buttons: PointerButtons
    var place: Place
    /// Nothing was pressed or let go with it.
    var isMove: Bool

    var bytes: [UInt8] {
        let (x, y) = switch place {
        case .at(let x, let y): (x, y)
        // Zero is in the middle, as QEMU wants it.
        case .by(let x, let y): (x + 0x7FFF, y + 0x7FFF)
        }
        return [5, buttons.rawValue] + UInt16(clamping: x).wire + UInt16(clamping: y).wire
    }

    /// Only a move can be forgotten for a later one: a press happens where it happened.
    func joined(with next: PointerReport) -> PointerReport? {
        guard isMove, next.isMove, buttons == next.buttons else { return nil }
        switch (place, next.place) {
        case (.at, .at): return next
        case (.by(let x, let y), .by(let moreX, let moreY)):
            guard abs(x + moreX) < 0x7FFF, abs(y + moreY) < 0x7FFF else { return nil }
            return PointerReport(buttons: buttons, place: .by(x: x + moreX, y: y + moreY), isMove: true)
        default: return nil
        }
    }
}

struct PointerButtons: OptionSet, Hashable, Sendable {
    let rawValue: UInt8

    static let left = PointerButtons(rawValue: 1 << 0)
    static let middle = PointerButtons(rawValue: 1 << 1)
    static let right = PointerButtons(rawValue: 1 << 2)
    /// A notch of the wheel is a button pressed and let go.
    static let wheelUp = PointerButtons(rawValue: 1 << 3)
    static let wheelDown = PointerButtons(rawValue: 1 << 4)
    static let wheelLeft = PointerButtons(rawValue: 1 << 5)
    static let wheelRight = PointerButtons(rawValue: 1 << 6)
    /// On the side of a mouse.
    static let back = PointerButtons(rawValue: 1 << 7)
}
