import CoreGraphics
import Foundation

/// The pointer as the machine draws it, given apart so that it follows the hand without waiting for the line.
struct PointerShape: Sendable, Equatable {
    let image: CGImage
    /// The pixel that points, from the top left.
    let tipX: Int
    let tipY: Int

    static func == (one: PointerShape, other: PointerShape) -> Bool { one.image === other.image }
}

extension PointerShape {
    /// Pixels, then a bit for each one that shows. The place of the rectangle is the one of the tip. `nil` for a pointer that is hidden.
    init?(from wire: Wire, in area: Area) async throws {
        try area.checkPointer()
        let bytesPerLine = (area.width + 7) / 8
        var pixels = try await wire.read(area.pixels * 4, Array.init)
        try await wire.read(bytesPerLine * area.height) { mask in
            for index in 0..<area.pixels {
                let (x, y) = (index % area.width, index / area.width)
                pixels[index * 4 + 3] = mask[y * bytesPerLine + x / 8] & (0x80 >> (x % 8)) == 0 ? 0 : 255
            }
        }
        self.init(pixels, startsWithBlue: true, in: area)
    }

    /// Pixels that say themselves how much they show. QEMU puts blue first, as in its own memory, where the protocol wants red first.
    init?(withAlphaFrom wire: Wire, in area: Area, isQEMU: Bool) async throws {
        let encoding = try await wire.s32()
        guard encoding == Encoding.raw.rawValue else { throw Fault.nonsense("un pointeur codé d’une façon inconnue, \(encoding)") }
        try area.checkPointer()
        self.init(try await wire.read(area.pixels * 4, Array.init), startsWithBlue: isQEMU, in: area)
    }

    private init?(_ pixels: [UInt8], startsWithBlue: Bool, in area: Area) {
        let starts = stride(from: 0, to: pixels.count, by: 4)
        guard starts.contains(where: { pixels[$0 + 3] != 0 }) else { return nil }
        // Colours should have been dimmed by the alpha already. One that is brighter tells that they were not: Windows gives them so.
        let isDimmed = !starts.contains { pixels[$0..<$0 + 3].contains { [alpha = pixels[$0 + 3]] in $0 > alpha } }
        let alpha: CGImageAlphaInfo = startsWithBlue ? (isDimmed ? .premultipliedFirst : .first) : (isDimmed ? .premultipliedLast : .last)
        let order: CGBitmapInfo = startsWithBlue ? .byteOrder32Little : .byteOrder32Big
        guard let provider = CGDataProvider(data: Data(pixels) as CFData), let colours = CGColorSpace(name: CGColorSpace.sRGB), let image = CGImage(
            width: area.width, height: area.height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: area.width * 4, space: colours,
            bitmapInfo: order.union(CGBitmapInfo(rawValue: alpha.rawValue)), provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
        ) else { return nil }
        self.init(image: image, tipX: min(area.x, area.width - 1), tipY: min(area.y, area.height - 1))
    }
}

extension Area {
    fileprivate func checkPointer() throws {
        guard width <= Limit.pointerSide, height <= Limit.pointerSide else { throw Fault.nonsense("un pointeur de \(width) × \(height)") }
    }
}
