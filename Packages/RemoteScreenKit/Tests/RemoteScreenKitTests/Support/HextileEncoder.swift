@testable import RemoteScreenKit

/// Writes a picture the way of Hextile. What a square has in common with the last one is not said again.
enum HextileEncoder {
    static func rectangle(_ area: Area, of sample: Sample) -> [UInt8] {
        var back: UInt32?, front: UInt32?
        let body = area.squares(of: 16).flatMap { square -> [UInt8] in
            let pixels = sample[square]
            let counts = Dictionary(grouping: pixels, by: \.self).mapValues(\.count)
            let common = counts.max { ($0.value, $0.key) < ($1.value, $1.key) }!.key
            // One rectangle for each run of a line: not the best there is, but right.
            var parts: [(colour: UInt32, bytes: [UInt8])] = []
            for y in 0..<square.height {
                var x = 0
                while x < square.width {
                    let colour = pixels[y * square.width + x], start = x
                    while x < square.width, pixels[y * square.width + x] == colour { x += 1 }
                    if colour != common { parts.append((colour, [UInt8(start << 4 | y), UInt8((x - start - 1) << 4)])) }
                }
            }
            let others = Set(parts.map(\.colour))
            let size = others.count > 1 ? 6 : 2
            guard parts.count <= 255, parts.count * size < square.pixels * 4 else {
                (back, front) = (nil, nil)
                return [1] + pixels.flatMap(\.pixel)
            }
            var kind: UInt8 = 0, bytes: [UInt8] = []
            if back != common { (kind, bytes, back) = (kind | 2, bytes + common.pixel, common) }
            if others.count == 1, let other = others.first, front != other { (kind, bytes, front) = (kind | 4, bytes + other.pixel, other) }
            if !parts.isEmpty { (kind, bytes) = (kind | 8, bytes + [UInt8(parts.count)]) }
            if others.count > 1 { (kind, front) = (kind | 16, nil) }
            return [kind] + bytes + parts.flatMap { others.count > 1 ? $0.colour.pixel + $0.bytes : $0.bytes }
        }
        return Speech.rectangle(area, .hextile, body)
    }
}

extension UInt32 {
    /// As it lies in memory, with something in the byte that means nothing.
    fileprivate var pixel: [UInt8] { blueFirst + [0xAB] }
}
