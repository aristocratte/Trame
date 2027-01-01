/// The names X11 gives to keys, which VNC took over.
extension RemoteKey {
    static let unknown = RemoteKey(keysym: 0)

    /// The key that types a character.
    init(typing letter: KeyboardLayout.Letter) {
        let scalar = letter.character.unicodeScalars.first?.value ?? 0
        if letter.isDead, let accent = Self.accents[letter.character] {
            self.init(keysym: accent)
        } else {
            // The first ones have the number of the character. The euro had its own before X11 knew Unicode.
            self.init(keysym: scalar < 0x100 || scalar == 0x20AC ? scalar : 0x0100_0000 + scalar)
        }
    }

    /// The key at a place that types nothing. `nil` for one that types what the layout says.
    init?(at place: ScanCode) {
        guard let keysym = Self.names[place] else { return nil }
        self.init(keysym: keysym)
    }

    /// Where a key that types nothing is.
    var place: ScanCode? { Self.places[keysym] }

    /// What a key types, for one named after its character.
    var letter: KeyboardLayout.Letter? {
        switch keysym {
        case 0x21...0x7E, 0xA1...0xFF, 0x20AC: Unicode.Scalar(keysym).map { KeyboardLayout.Letter(character: Character($0)) }
        case 0x0100_0100...0x0110_FFFF: Unicode.Scalar(keysym - 0x0100_0000).map { KeyboardLayout.Letter(character: Character($0)) }
        default: nil
        }
    }

    private static let accents: [Character: UInt32] = ["`": 0xFE50, "´": 0xFE51, "^": 0xFE52, "~": 0xFE53, "¨": 0xFE57, "˚": 0xFE58, "ˇ": 0xFE5A, "¸": 0xFE5B]

    private static let names: [ScanCode: UInt32] = [
        0x0E: 0xFF08, .tab: 0xFF09, .return: 0xFF0D, 0x01: 0xFF1B, .space: 0x20,
        .shift: 0xFFE1, .rightShift: 0xFFE2, .control: 0xFFE3, .rightControl: 0xFFE4, .alt: 0xFFE9, .altGr: 0xFE03, .super: 0xFFEB, .rightSuper: 0xFFEC,
        .capsLock: 0xFFE5, .numLock: 0xFF7F, 0x46: 0xFF14, 0x54: 0xFF61, 0xC6: 0xFF13, 0xDD: 0xFF67,
        // F1 to F12
        0x3B: 0xFFBE, 0x3C: 0xFFBF, 0x3D: 0xFFC0, 0x3E: 0xFFC1, 0x3F: 0xFFC2, 0x40: 0xFFC3, 0x41: 0xFFC4, 0x42: 0xFFC5, 0x43: 0xFFC6, 0x44: 0xFFC7,
        0x57: 0xFFC8, 0x58: 0xFFC9,
        // Insert, delete, home, end, page up, page down, left, up, right, down
        0xD2: 0xFF63, 0xD3: 0xFFFF, 0xC7: 0xFF50, 0xCF: 0xFF57, 0xC9: 0xFF55, 0xD1: 0xFF56, 0xCB: 0xFF51, 0xC8: 0xFF52, 0xCD: 0xFF53, 0xD0: 0xFF54,
        // The keypad: 0 to 9, then . * + / enter - =
        0x52: 0xFFB0, 0x4F: 0xFFB1, 0x50: 0xFFB2, 0x51: 0xFFB3, 0x4B: 0xFFB4, 0x4C: 0xFFB5, 0x4D: 0xFFB6, 0x47: 0xFFB7, 0x48: 0xFFB8, 0x49: 0xFFB9,
        0x53: 0xFFAE, 0x37: 0xFFAA, 0x4E: 0xFFAB, 0xB5: 0xFFAF, 0x9C: 0xFF8D, 0x4A: 0xFFAD, 0x59: 0xFFBD,
    ]

    private static let places = Dictionary(uniqueKeysWithValues: names.map { ($1, $0) })
}
