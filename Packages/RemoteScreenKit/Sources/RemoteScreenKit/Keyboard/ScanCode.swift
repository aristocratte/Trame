/// The place of a key on a PC keyboard, as the first PC numbered them. Those that came later, sent after a byte E0, have their high bit set.
///
/// A machine told of places types what its own keyboard has there, whatever this Mac has.
struct ScanCode: RawRepresentable, Hashable, Sendable, ExpressibleByIntegerLiteral {
    let rawValue: UInt8

    init(rawValue: UInt8) { self.rawValue = rawValue }
    init(integerLiteral value: UInt8) { rawValue = value }
}

extension ScanCode {
    static let shift: ScanCode = 0x2A, rightShift: ScanCode = 0x36
    static let control: ScanCode = 0x1D, rightControl: ScanCode = 0x9D
    static let alt: ScanCode = 0x38, altGr: ScanCode = 0xB8
    static let `super`: ScanCode = 0xDB, rightSuper: ScanCode = 0xDC
    static let capsLock: ScanCode = 0x3A, numLock: ScanCode = 0x45
    static let space: ScanCode = 0x39, `return`: ScanCode = 0x1C, tab: ScanCode = 0x0F

    /// Where a key of the Mac is. `isISO` for a keyboard with a key between the left shift and the bottom row, where the Mac swaps two numbers.
    init?(macKey: UInt16, isISO: Bool) {
        switch macKey {
        case 10: self = isISO ? 0x29 : 0x56
        case 50: self = isISO ? 0x56 : 0x29
        default:
            guard let place = Self.places[macKey] else { return nil }
            self = place
        }
    }

    /// By the numbers of the Mac, that follow no order.
    private static let places: [UInt16: ScanCode] = [
        // 1 2 3 4 5 6 7 8 9 0 - =
        18: 0x02, 19: 0x03, 20: 0x04, 21: 0x05, 23: 0x06, 22: 0x07, 26: 0x08, 28: 0x09, 25: 0x0A, 29: 0x0B, 27: 0x0C, 24: 0x0D,
        // Q W E R T Y U I O P [ ]
        12: 0x10, 13: 0x11, 14: 0x12, 15: 0x13, 17: 0x14, 16: 0x15, 32: 0x16, 34: 0x17, 31: 0x18, 35: 0x19, 33: 0x1A, 30: 0x1B,
        // A S D F G H J K L ; ' \
        0: 0x1E, 1: 0x1F, 2: 0x20, 3: 0x21, 5: 0x22, 4: 0x23, 38: 0x24, 40: 0x25, 37: 0x26, 41: 0x27, 39: 0x28, 42: 0x2B,
        // Z X C V B N M , . /
        6: 0x2C, 7: 0x2D, 8: 0x2E, 9: 0x2F, 11: 0x30, 45: 0x31, 46: 0x32, 43: 0x33, 47: 0x34, 44: 0x35,
        49: space, 36: `return`, 48: tab, 51: 0x0E, 53: 0x01,
        56: shift, 60: rightShift, 59: control, 62: rightControl, 58: alt, 61: altGr, 55: `super`, 54: rightSuper, 57: capsLock,
        // F1 to F12, then F13 to F15: print screen, scroll lock and pause are there on a PC.
        122: 0x3B, 120: 0x3C, 99: 0x3D, 118: 0x3E, 96: 0x3F, 97: 0x40, 98: 0x41, 100: 0x42, 101: 0x43, 109: 0x44, 103: 0x57, 111: 0x58,
        105: 0x54, 107: 0x46, 113: 0xC6,
        // Insert (help on older Macs), home, page up, delete, end, page down, the arrows, the menu key of a PC keyboard.
        114: 0xD2, 115: 0xC7, 116: 0xC9, 117: 0xD3, 119: 0xCF, 121: 0xD1, 123: 0xCB, 124: 0xCD, 125: 0xD0, 126: 0xC8, 110: 0xDD,
        // The keypad: 0 to 9, then . * + clear / enter - =
        82: 0x52, 83: 0x4F, 84: 0x50, 85: 0x51, 86: 0x4B, 87: 0x4C, 88: 0x4D, 89: 0x47, 91: 0x48, 92: 0x49,
        65: 0x53, 67: 0x37, 69: 0x4E, 71: numLock, 75: 0xB5, 76: 0x9C, 78: 0x4A, 81: 0x59,
        // The keys only a Japanese keyboard has.
        93: 0x7D, 94: 0x73, 95: 0x7E, 102: 0x7B, 104: 0x79,
    ]

    /// The digits and the point of the keypad, that are arrows while num lock is off.
    var needsNumLock: Bool { (0x47...0x53).contains(rawValue) && rawValue != 0x4A && rawValue != 0x4E }
}
