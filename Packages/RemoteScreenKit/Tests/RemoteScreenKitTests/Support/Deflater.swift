import zlib

/// The other end of an `Inflater`: one stream for a whole conversation, flushed after each rectangle as QEMU does.
final class Deflater {
    private let stream = UnsafeMutablePointer<z_stream>.allocate(capacity: 1)

    init(level: Int32 = 2) {
        stream.initialize(to: z_stream())
        precondition(deflateInit_(stream, level, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK)
    }

    deinit {
        deflateEnd(stream)
        stream.deallocate()
    }

    func deflate(_ bytes: [UInt8]) -> [UInt8] {
        var input = bytes
        var output = [UInt8](repeating: 0, count: Int(deflateBound(stream, UInt(bytes.count))) + 64)
        let left = input.withUnsafeMutableBufferPointer { from in
            output.withUnsafeMutableBufferPointer { to in
                (stream.pointee.next_in, stream.pointee.avail_in) = (from.baseAddress, UInt32(from.count))
                (stream.pointee.next_out, stream.pointee.avail_out) = (to.baseAddress, UInt32(to.count))
                precondition(zlib.deflate(stream, Z_SYNC_FLUSH) == Z_OK && stream.pointee.avail_in == 0)
                return Int(stream.pointee.avail_out)
            }
        }
        return Array(output.dropLast(left))
    }
}
