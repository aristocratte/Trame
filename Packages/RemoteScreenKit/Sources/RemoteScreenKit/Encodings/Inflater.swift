import zlib

/// One stream of zlib, that goes on from one rectangle to the next: what came before is needed to read what follows.
final class Inflater {
    // zlib keeps the address: it must never move.
    private let stream = UnsafeMutablePointer<z_stream>.allocate(capacity: 1)
    private var output: [UInt8] = []

    init() throws {
        stream.initialize(to: z_stream())
        guard inflateInit_(stream, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK else {
            stream.deallocate()
            throw Fault.noMemory
        }
    }

    deinit {
        inflateEnd(stream)
        stream.deallocate()
    }

    func reset() { inflateReset(stream) }

    /// Gives all that `input` becomes, which can be no more than `limit` bytes, however little came.
    func inflate(_ input: UnsafeRawBufferPointer, limit: Int, _ body: (UnsafeRawBufferPointer) throws -> Void) throws {
        stream.pointee.next_in = UnsafeMutablePointer(mutating: input.baseAddress?.assumingMemoryBound(to: UInt8.self))
        stream.pointee.avail_in = UInt32(input.count)
        var count = 0
        repeat {
            // One byte more than allowed is enough to know that there is too much.
            if count == output.count { output += Array(repeating: 0, count: min(max(output.count, 65_536), limit + 1 - output.count)) }
            let status = output.withUnsafeMutableBufferPointer { room in
                stream.pointee.next_out = room.baseAddress! + count
                stream.pointee.avail_out = UInt32(room.count - count)
                defer { count = room.count - Int(stream.pointee.avail_out) }
                return zlib.inflate(stream, Z_SYNC_FLUSH)
            }
            // The last one only means that there is nothing left to do.
            guard [Z_OK, Z_STREAM_END, Z_BUF_ERROR].contains(status) else { throw Fault.nonsense("un flux compressé abîmé") }
            guard count <= limit else { throw Fault.nonsense("un rectangle qui déborde") }
        } while count == output.count
        try output.withUnsafeBytes { try body(UnsafeRawBufferPointer(rebasing: $0[..<count])) }
    }
}
