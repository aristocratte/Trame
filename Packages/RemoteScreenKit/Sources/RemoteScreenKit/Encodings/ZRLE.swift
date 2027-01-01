/// Squares of 64 pixels, each written in the shortest of a few ways, then compressed all together.
final class ZRLE {
    private let inflater: Inflater
    private var palette = [UInt32](repeating: 0, count: 256)

    init() throws { inflater = try Inflater() }

    func draw(_ area: Area, from wire: Wire, on canvas: Canvas) async throws {
        let count = Int(try await wire.u32())
        guard count <= area.mostCompressed else { throw Fault.nonsense("un rectangle de \(count) octets") }
        // The longest a square can be: a pixel is three bytes and the length of its run, after a palette that may be of no use.
        let longest = area.pixels * 4 + area.squares(of: 64).reduce(0) { longest, _ in longest + 1 + 127 * 3 }
        try await wire.read(count) { data in
            try inflater.inflate(data, limit: longest) { bytes in
                var bytes = Bytes(bytes)
                for square in area.squares(of: 64) { try draw(square, &bytes, on: canvas) }
            }
        }
    }

    private func draw(_ square: Area, _ bytes: inout Bytes, on canvas: Canvas) throws {
        let kind = try bytes.take()
        switch kind {
        case 0: canvas.draw(try bytes.take(square.pixels * 3), .blueFirst, in: square)
        case 1: canvas.fill(square, with: ColourOrder.blueFirst.colour(try bytes.take(3)))
        case 2...16:
            try readPalette(kind, &bytes)
            let bits = kind == 2 ? 1 : kind <= 4 ? 2 : 4
            canvas.draw(try bytes.take((square.width * bits + 7) / 8 * square.height), bitsPerPixel: bits, palette, in: square)
        case 128: try drawRuns(in: square, on: canvas) { (ColourOrder.blueFirst.colour(try bytes.take(3)), try bytes.takeLength(upTo: $0)) }
        case 130...255:
            try readPalette(kind - 128, &bytes)
            try drawRuns(in: square, on: canvas) { left in
                let index = try bytes.take()
                return (palette[index & 127], index < 128 ? 1 : try bytes.takeLength(upTo: left))
            }
        default: throw Fault.nonsense("un carré d’une sorte inconnue, \(kind)")
        }
    }

    /// The colours that are not given are black: a number past the last one can only be a mistake.
    private func readPalette(_ count: Int, _ bytes: inout Bytes) throws {
        let colours = try bytes.take(count * 3)
        for index in palette.indices { palette[index] = index < count ? ColourOrder.blueFirst.colour(colours + index * 3) : 0 }
    }

    /// Pixels of the same colour that follow each other, from one line to the next. `next` is told how many are left.
    private func drawRuns(in square: Area, on canvas: Canvas, _ next: (Int) throws -> (colour: UInt32, length: Int)) throws {
        var left = square.pixels, x = 0, line = canvas.row(square.y, from: square.x)
        while left > 0 {
            var (colour, length) = try next(left)
            left -= length
            while length > 0 {
                let part = min(length, square.width - x)
                (line + x).fill(part, with: colour)
                (x, length) = (x + part, length - part)
                if x == square.width { (x, line) = (0, line + canvas.width) }
            }
        }
    }
}

extension Bytes {
    /// One, and all the bytes up to the first that is not 255.
    fileprivate mutating func takeLength(upTo most: Int) throws -> Int {
        var length = 1, byte = 255
        while byte == 255 {
            byte = try take()
            length += byte
            guard length <= most else { throw Fault.nonsense("un carré qui déborde") }
        }
        return length
    }
}
