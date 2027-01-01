@testable import RemoteScreenKit

/// A picture to send in every way there is: 0x00RRGGBB, line after line.
struct Sample: Equatable {
    let width: Int
    let height: Int
    var pixels: [UInt32]

    init(width: Int, height: Int, _ colour: (_ x: Int, _ y: Int) -> UInt32) {
        (self.width, self.height) = (width, height)
        pixels = (0..<height).flatMap { y in (0..<width).map { x in colour(x, y) } }
    }

    var everything: Area { Area(x: 0, y: 0, width: width, height: height) }

    subscript(area: Area) -> [UInt32] {
        (area.y..<area.y + area.height).flatMap { y in pixels[y * width + area.x..<y * width + area.x + area.width] }
    }

    mutating func draw(_ other: [UInt32], in area: Area) {
        for y in 0..<area.height {
            for x in 0..<area.width { pixels[(area.y + y) * width + area.x + x] = other[y * area.width + x] }
        }
    }
}

extension Sample {
    /// A desktop: a flat background, a window with something that looks like text, a gradient, and a corner of noise.
    static func desktop(width: Int, height: Int) -> Sample {
        var noise: UInt32 = 0x2545_F491
        return Sample(width: width, height: height) { x, y in
            noise ^= noise << 13; noise ^= noise >> 17; noise ^= noise << 5
            let inWindow = x > width / 8 && x < width / 2 && y > height / 6 && y < height * 3 / 4
            if inWindow { return (x * 7 + y / 9 * 13) % 11 < 4 && y % 9 < 6 ? 0x00E6_E6E6 : 0x0020_2023 }
            if x > width * 3 / 4, y < height / 3 { return noise & 0x00FF_FFFF }
            if y > height * 4 / 5 { return UInt32(x * 255 / width) << 16 | UInt32(y * 255 / height) << 8 | 0x40 }
            return (x / 16 + y / 16) % 7 == 0 ? 0x00F2_682A : 0x0010_4060
        }
    }

    var raw: [UInt8] { raw(everything) }
    func raw(_ area: Area) -> [UInt8] { self[area].flatMap { [UInt8(truncatingIfNeeded: $0), UInt8(truncatingIfNeeded: $0 >> 8), UInt8(truncatingIfNeeded: $0 >> 16), 0] } }
}

extension Picture {
    /// What is on show, to compare with what was sent.
    var sample: Sample {
        surface.lock(options: .readOnly, seed: nil)
        defer { surface.unlock(options: .readOnly, seed: nil) }
        return Sample(width: surface.width, height: surface.height) { x, y in
            let pixel = surface.baseAddress.load(fromByteOffset: y * surface.bytesPerRow + x * 4, as: UInt32.self)
            // Every pixel has to be opaque.
            return pixel >> 24 == 255 ? pixel & 0x00FF_FFFF : pixel
        }
    }
}
