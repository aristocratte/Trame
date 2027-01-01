/// What a program wants to know of the mouse.
enum MouseTracking: Equatable {
    case none
    /// As X10 did: presses, and nothing about the keys held.
    case presses
    case buttons, drags, moves
}

enum CursorShape: Equatable {
    case block, underline, bar
}

/// The switches a program can turn.
struct Modes: Equatable {
    var inserts = false
    /// A line feed also goes back to the first column, and Return sends both.
    var linefeedReturns = false

    var applicationCursorKeys = false
    var applicationKeypad = false
    var reversesColors = false
    var usesOrigin = false
    var wraps = true
    var showsCursor = true
    var reportsFocus = false
    /// On the screen of a program, the wheel presses the arrow keys.
    var wheelMovesCursor = true
    var bracketsPaste = false
    /// The program is in the middle of a drawing: nothing should show until it is done.
    var holdsDrawing = false

    var mouse = MouseTracking.none
    /// Reports that hold any column, instead of the 223 of X10.
    var reportsMouseInSGR = false

    var cursorShape = CursorShape.block
    var cursorBlinks = true

    /// The private modes that are a plain switch, by their number.
    static func plainSwitch(_ number: Int) -> WritableKeyPath<Modes, Bool>? {
        switch number {
        case 1: \.applicationCursorKeys
        case 5: \.reversesColors
        case 6: \.usesOrigin
        case 7: \.wraps
        case 25: \.showsCursor
        case 66: \.applicationKeypad
        case 1004: \.reportsFocus
        case 1006: \.reportsMouseInSGR
        case 1007: \.wheelMovesCursor
        case 2004: \.bracketsPaste
        case 2026: \.holdsDrawing
        default: nil
        }
    }

    static func tracking(_ number: Int) -> MouseTracking? {
        switch number {
        case 9: .presses
        case 1000: .buttons
        case 1002: .drags
        case 1003: .moves
        default: nil
        }
    }
}
