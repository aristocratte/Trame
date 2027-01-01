/// A rectangle in the way that suits it: one colour, a few, all of them, or a photo. Four streams go on from one rectangle to the next.
final class Tight {
    private let streams: [Inflater]
    private var palette = [UInt32](repeating: 0, count: 256)

    init() throws { streams = try (0..<4).map { _ in try Inflater() } }

    func draw(_ area: Area, from wire: Wire, on canvas: Canvas) async throws {
        let control = Int(try await wire.u8())
        for index in streams.indices where control >> index & 1 == 1 { streams[index].reset() }
        switch control >> 4 {
        case 0..<8:
            let filter = control >> 6 & 1 == 1 ? try await wire.u8() : 0
            try await draw(area, filter: filter, streams[control >> 4 & 3], from: wire, on: canvas)
        case 8: canvas.fill(area, with: try await wire.read(3) { ColourOrder.redFirst.colour($0.baseAddress!.assumingMemoryBound(to: UInt8.self)) })
        case 9: try await wire.read(wire.compactLength()) { try drawPhoto($0, in: area, on: canvas) }
        case let kind: throw Fault.nonsense("un rectangle d’une sorte inconnue, \(kind)")
        }
    }

    private func draw(_ area: Area, filter: UInt8, _ stream: Inflater, from wire: Wire, on canvas: Canvas) async throws {
        switch filter {
        case 0: try await read(area.pixels * 3, stream, from: wire) { canvas.draw($0, .redFirst, in: area) }
        case 1:
            let count = Int(try await wire.u8()) + 1
            try await wire.read(count * 3) { bytes in
                let colours = bytes.baseAddress!.assumingMemoryBound(to: UInt8.self)
                // As for ZRLE, a number past the last colour can only be a mistake, and is black.
                for index in palette.indices { palette[index] = index < count ? ColourOrder.redFirst.colour(colours + index * 3) : 0 }
            }
            let bits = count <= 2 ? 1 : 8
            try await read((area.width * bits + 7) / 8 * area.height, stream, from: wire) { canvas.draw($0, bitsPerPixel: bits, palette, in: area) }
        case 2: try await read(area.pixels * 3, stream, from: wire) { drawSlope($0, in: area, on: canvas) }
        default: throw Fault.nonsense("un filtre inconnu, \(filter)")
        }
    }

    /// Gives exactly `count` bytes. Under twelve they come as they are: compressed, they would only be longer.
    private func read(_ count: Int, _ stream: Inflater, from wire: Wire, _ draw: (UnsafePointer<UInt8>) -> Void) async throws {
        if count < 12 { return try await wire.read(count) { var bytes = Bytes($0); draw(try bytes.take(count)) } }
        try await wire.read(wire.compactLength()) { data in
            try stream.inflate(data, limit: count) { var bytes = Bytes($0); draw(try bytes.take(count)) }
        }
    }

    /// Each colour is told by how far it is from what its neighbours on the left and above let expect.
    private func drawSlope(_ bytes: UnsafePointer<UInt8>, in area: Area, on canvas: Canvas) {
        // Red, green and blue of the line above, after a pixel of nothing on its left.
        var above = [Int](repeating: 0, count: (area.width + 1) * 3)
        for y in 0..<area.height {
            let line = canvas.row(area.y + y, from: area.x)
            var left = [0, 0, 0], corner = [0, 0, 0]
            for x in 0..<area.width {
                for part in 0..<3 {
                    let up = above[(x + 1) * 3 + part]
                    let expected = min(max(left[part] + up - corner[part], 0), 255)
                    left[part] = (expected + Int(bytes[(y * area.width + x) * 3 + part])) & 255
                    corner[part] = up
                    above[(x + 1) * 3 + part] = left[part]
                }
                line[x] = UInt32(left[0] << 16 | left[1] << 8 | left[2])
            }
        }
    }
}

extension Wire {
    /// One to three bytes: the first two say if there is another.
    fileprivate func compactLength() async throws -> Int {
        let first = Int(try await u8())
        guard first & 0x80 != 0 else { return first }
        let second = Int(try await u8())
        guard second & 0x80 != 0 else { return first & 0x7F | second << 7 }
        return first & 0x7F | (second & 0x7F) << 7 | Int(try await u8()) << 14
    }
}
