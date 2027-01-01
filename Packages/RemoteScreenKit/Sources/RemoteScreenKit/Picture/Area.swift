/// A rectangle of the picture, in pixels from its top left corner.
struct Area: Equatable, Sendable {
    var x: Int
    var y: Int
    var width: Int
    var height: Int

    var isEmpty: Bool { width == 0 || height == 0 }
    var pixels: Int { width * height }

    /// More bytes than any encoding needs, even for noise that nothing can compress.
    var mostCompressed: Int { pixels * 5 + 65_536 }

    /// Cut into squares of `side`, line after line. The last ones are what is left.
    func squares(of side: Int) -> some Sequence<Area> {
        stride(from: y, to: y + height, by: side).lazy.flatMap { top in
            stride(from: x, to: x + width, by: side).lazy.map { left in
                Area(x: left, y: top, width: Swift.min(side, x + width - left), height: Swift.min(side, y + height - top))
            }
        }
    }
}

extension Area {
    init(from wire: Wire) async throws {
        self = try await wire.read(8) { bytes in
            let numbers = (0..<4).map { Int(bytes.loadUnaligned(fromByteOffset: $0 * 2, as: UInt16.self).bigEndian) }
            return Area(x: numbers[0], y: numbers[1], width: numbers[2], height: numbers[3])
        }
    }
}
