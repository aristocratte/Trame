struct RGB: Hashable {
    var red, green, blue: UInt8

    /// In one go: every letter on the screen looks for its ink.
    func hash(into hasher: inout Hasher) { hasher.combine(UInt32(red) << 16 | UInt32(green) << 8 | UInt32(blue)) }
}

/// A colour as a program asks for it.
enum Ink: Equatable {
    /// The colour the app gives to text, or to what is behind it.
    case standard
    /// One of the 256 of xterm.
    case palette(UInt8)
    case exact(RGB)
}

enum Underline: Equatable {
    case none, single, double, curly, dotted, dashed
}

struct Traits: OptionSet {
    let rawValue: UInt8

    static let bold = Traits(rawValue: 1)
    static let dim = Traits(rawValue: 2)
    static let italic = Traits(rawValue: 4)
    static let inverse = Traits(rawValue: 8)
    static let hidden = Traits(rawValue: 16)
    static let struck = Traits(rawValue: 32)
}

/// How letters are written until the program says otherwise.
struct Pen: Equatable {
    var ink = Ink.standard
    var ground = Ink.standard
    var underline = Underline.none
    var traits: Traits = []
}
