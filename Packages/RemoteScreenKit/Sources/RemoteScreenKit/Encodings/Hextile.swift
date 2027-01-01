/// Squares of 16 pixels: a colour, and smaller rectangles over it.
enum Hextile {
    private struct Parts: OptionSet {
        let rawValue: UInt8
        static let raw = Parts(rawValue: 1)
        static let back = Parts(rawValue: 2)
        static let front = Parts(rawValue: 4)
        static let rectangles = Parts(rawValue: 8)
        static let colours = Parts(rawValue: 16)
    }

    static func draw(_ area: Area, from wire: Wire, on canvas: Canvas) async throws {
        // Those of the last square, as long as nothing else is said.
        var back: UInt32 = 0, front: UInt32 = 0
        for square in area.squares(of: 16) {
            let parts = Parts(rawValue: try await wire.u8())
            if parts.contains(.raw) {
                try await canvas.draw(from: wire, in: square)
                continue
            }
            if parts.contains(.back) { back = try await wire.read(4) { $0.loadUnaligned(as: UInt32.self) } }
            if parts.contains(.front) { front = try await wire.read(4) { $0.loadUnaligned(as: UInt32.self) } }
            canvas.fill(square, with: back)
            guard parts.contains(.rectangles) else { continue }
            let count = Int(try await wire.u8()), size = parts.contains(.colours) ? 6 : 2
            try await wire.read(count * size) { bytes in
                for start in stride(from: 0, to: count * size, by: size) {
                    let colour = size == 6 ? bytes.loadUnaligned(fromByteOffset: start, as: UInt32.self) : front
                    let (place, extent) = (Int(bytes[start + size - 2]), Int(bytes[start + size - 1]))
                    let part = Area(x: square.x + place >> 4, y: square.y + place & 15, width: extent >> 4 + 1, height: extent & 15 + 1)
                    guard part.x + part.width <= square.x + square.width, part.y + part.height <= square.y + square.height else {
                        throw Fault.nonsense("un carré qui déborde")
                    }
                    canvas.fill(part, with: colour)
                }
            }
        }
    }
}
