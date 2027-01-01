import Foundation

/// Reads what the machine sends in the pieces the protocol speaks of, however the line has cut them.
final class Wire {
    /// There is nothing more to read, and never will be.
    struct HungUp: Error {}

    private var source: AsyncThrowingStream<Data, any Error>.AsyncIterator
    private var held: [UInt8] = []
    /// Where what is not read yet starts.
    private var start = 0

    init(_ source: AsyncThrowingStream<Data, any Error>) { self.source = source.makeAsyncIterator() }

    /// Gives the next `count` bytes, side by side, once they are all there.
    func read<Result>(_ count: Int, _ body: (UnsafeRawBufferPointer) throws -> Result) async throws -> Result {
        try await wait(for: count)
        defer { start += count }
        return try held.withUnsafeBytes { try body(UnsafeRawBufferPointer(rebasing: $0[start..<start + count])) }
    }

    /// Lets go of bytes without ever holding them together.
    func skip(_ count: Int) async throws {
        var left = count
        while left > 0 {
            let part = min(left, 65_536)
            try await wait(for: part)
            start += part
            left -= part
        }
    }

    func u8() async throws -> UInt8 { try await read(1) { $0[0] } }
    func u16() async throws -> Int { try await read(2) { Int($0.loadUnaligned(as: UInt16.self).bigEndian) } }
    func u32() async throws -> UInt32 { try await read(4) { $0.loadUnaligned(as: UInt32.self).bigEndian } }
    func s32() async throws -> Int32 { Int32(bitPattern: try await u32()) }

    private func wait(for count: Int) async throws {
        while held.count - start < count {
            guard let more = try await source.next(isolation: #isolation) else { throw HungUp() }
            if start == held.count {
                held.removeAll(keepingCapacity: true)
                start = 0
            } else if start > 65_536 {
                held.removeSubrange(..<start)
                start = 0
            }
            held.append(contentsOf: more)
        }
    }
}
