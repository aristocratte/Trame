/// The sets of letters of a VT100. One of them draws lines, for programs that do not write UTF-8.
struct CharacterSets: Equatable {
    enum Repertoire: Equatable {
        case ascii, british, drawing
    }

    /// The four sets a program may prepare, G0 to G3.
    private var prepared: [Repertoire] = [.ascii, .ascii, .ascii, .ascii]
    private var current = 0
    /// For the next letter only.
    private var once: Int?

    /// Whether letters mean what they are.
    var isPlain: Bool { once == nil && prepared[current] == .ascii }

    /// `ESC ( 0`
    mutating func prepare(_ slot: Int, with name: UInt8) {
        prepared[slot] = switch name {
        case UInt8(ascii: "0"), UInt8(ascii: "2"): .drawing
        case UInt8(ascii: "A"): .british
        default: .ascii
        }
    }

    mutating func use(_ slot: Int) { current = slot }
    mutating func useOnce(_ slot: Int) { once = slot }

    mutating func translate(_ letter: Unicode.Scalar) -> Unicode.Scalar {
        let repertoire = prepared[once ?? current]
        once = nil
        return switch repertoire {
        case .ascii: letter
        case .british: letter == "#" ? "£" : letter
        case .drawing: 0x5F...0x7E ~= letter.value ? Self.drawing[Int(letter.value) - 0x5F] : letter
        }
    }

    /// From `_` to `~`.
    private static let drawing = Array("\u{A0}◆▒␉␌␍␊°±␤␋┘┐┌└┼⎺⎻─⎼⎽├┤┴┬│≤≥π≠£·".unicodeScalars)
}
