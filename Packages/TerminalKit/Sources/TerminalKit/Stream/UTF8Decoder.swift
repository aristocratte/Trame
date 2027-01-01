/// Puts letters together from bytes that may come one at a time.
struct UTF8Decoder {
    enum Step {
        case incomplete
        case letter(Unicode.Scalar)
        /// These bytes make no letter.
        case broken
        /// Nor do the ones before, but this one may begin another: give it again.
        case brokenBefore
    }

    private var value: UInt32 = 0
    private var missing = 0
    /// What the next byte may be. The first ones after `E0`, `ED`, `F0` and `F4` have fewer choices, which leaves out what is written too long.
    private var allowed: ClosedRange<UInt8> = 0x80...0xBF

    var isInTheMiddle: Bool { missing > 0 }

    mutating func removeAll() { self = UTF8Decoder() }

    mutating func add(_ byte: UInt8) -> Step {
        guard missing > 0 else { return start(byte) }
        guard allowed.contains(byte) else {
            removeAll()
            return .brokenBefore
        }
        value = value << 6 | UInt32(byte & 0x3F)
        missing -= 1
        allowed = 0x80...0xBF
        guard missing == 0 else { return .incomplete }
        return Unicode.Scalar(value).map(Step.letter) ?? .broken
    }

    private mutating func start(_ byte: UInt8) -> Step {
        switch byte {
        case 0x00...0x7F: return .letter(Unicode.Scalar(byte))
        case 0xC2...0xDF: (value, missing) = (UInt32(byte & 0x1F), 1)
        case 0xE0...0xEF: (value, missing) = (UInt32(byte & 0x0F), 2)
        case 0xF0...0xF4: (value, missing) = (UInt32(byte & 0x07), 3)
        default: return .broken
        }
        allowed = switch byte {
        case 0xE0: 0xA0...0xBF
        case 0xED: 0x80...0x9F
        case 0xF0: 0x90...0xBF
        case 0xF4: 0x80...0x8F
        default: 0x80...0xBF
        }
        return .incomplete
    }
}
