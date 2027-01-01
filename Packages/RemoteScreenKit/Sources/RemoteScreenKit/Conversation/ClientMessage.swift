/// What this side says to the machine.
enum ClientMessage: Equatable, Sendable {
    /// An answer of the greeting.
    case raw([UInt8])
    /// 32 bits a pixel, blue first in memory: QEMU's own format and the one of this Mac, so nobody converts anything.
    case pixelFormat
    /// All that this side understands, what it likes best first.
    case encodings
    /// The next picture, or only what changes from now on.
    case look(width: Int, height: Int, onlyChanges: Bool)
    /// Asks about one pixel, only to be heard.
    case stillHere
    case key(RemoteStroke)
    case pointer(PointerReport)

    var bytes: [UInt8] {
        switch self {
        case .raw(let bytes): return bytes
        case .pixelFormat:
            let bits: [UInt8] = [32, 24], littleEndian: UInt8 = 0, trueColour: UInt8 = 1
            return [0, 0, 0, 0] + bits + [littleEndian, trueColour, 0, 255, 0, 255, 0, 255, 16, 8, 0, 0, 0, 0]
        case .encodings:
            let numbers = Encoding.allCases.map(\.rawValue) + Wish.allCases.map(\.rawValue) + News.allCases.map(\.rawValue)
            return [2, 0] + UInt16(numbers.count).wire + numbers.flatMap(\.wire)
        case .look(let width, let height, let onlyChanges):
            return [3, onlyChanges ? 1 : 0, 0, 0, 0, 0] + UInt16(width).wire + UInt16(height).wire
        case .stillHere: return ClientMessage.look(width: 1, height: 1, onlyChanges: true).bytes
        case .key(let stroke): return stroke.bytes
        case .pointer(let report): return report.bytes
        }
    }

    /// Not the first picture: it is there when the screen comes on show.
    var isForWhoLooks: Bool { if case .look(_, _, onlyChanges: true) = self { true } else { false } }

    /// The two in one, when nothing is lost by it.
    func joined(with next: ClientMessage) -> ClientMessage? {
        guard case .pointer(let report) = self, case .pointer(let later) = next else { return nil }
        return report.joined(with: later).map { .pointer($0) }
    }
}

extension FixedWidthInteger {
    /// The bytes on the line, the heaviest first.
    var wire: [UInt8] { withUnsafeBytes(of: bigEndian, Array.init) }
}
