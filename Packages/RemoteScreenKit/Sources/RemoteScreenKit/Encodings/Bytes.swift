/// What is left to read of a rectangle that is already in memory.
struct Bytes {
    private var next: UnsafePointer<UInt8>
    private var left: Int

    init(_ bytes: UnsafeRawBufferPointer) {
        // Nothing is ever read at this address when there are no bytes.
        next = bytes.baseAddress?.assumingMemoryBound(to: UInt8.self) ?? UnsafePointer(bitPattern: 1)!
        left = bytes.count
    }

    /// The next `count` bytes, that are there for sure.
    mutating func take(_ count: Int) throws -> UnsafePointer<UInt8> {
        guard count <= left else { throw Fault.nonsense("un rectangle trop court") }
        defer { (next, left) = (next + count, left - count) }
        return next
    }

    mutating func take() throws -> Int { Int(try take(1)[0]) }
}

/// Three bytes make a pixel, in the order of the encoding.
enum ColourOrder {
    case blueFirst
    case redFirst

    func colour(_ bytes: UnsafePointer<UInt8>) -> UInt32 {
        let (first, green, last) = (UInt32(bytes[0]), UInt32(bytes[1]) << 8, UInt32(bytes[2]))
        return self == .blueFirst ? first | green | last << 16 : first << 16 | green | last
    }
}
