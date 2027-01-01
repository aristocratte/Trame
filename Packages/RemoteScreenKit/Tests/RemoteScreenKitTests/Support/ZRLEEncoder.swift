@testable import RemoteScreenKit

/// Writes a picture the way of ZRLE, each square in the way it is told to.
final class ZRLEEncoder {
    enum Way: CaseIterable { case shortest, raw, runs, paletteRuns, packed }
    private let deflater = Deflater()

    func rectangle(_ area: Area, of sample: Sample, _ way: Way = .shortest) -> [UInt8] {
        let pressed = deflater.deflate(area.squares(of: 64).flatMap { square(sample[$0], width: $0.width, way) })
        return Speech.rectangle(area, .zrle, UInt32(pressed.count).wire + pressed)
    }

    private func square(_ pixels: [UInt32], width: Int, _ way: Way) -> [UInt8] {
        let colours = Array(Set(pixels)).sorted()
        if colours.count == 1 { return [1] + colours[0].blueFirst }
        let palette = colours.flatMap(\.blueFirst), runs = runs(of: pixels)
        func index(_ colour: UInt32) -> Int { colours.firstIndex(of: colour)! }

        var ways: [Way: [UInt8]] = [:]
        ways[.raw] = [0] + pixels.flatMap(\.blueFirst)
        ways[.runs] = [128] + runs.flatMap { $0.colour.blueFirst + length($0.count) }
        if colours.count <= 127 {
            let numbered = runs.flatMap { run -> [UInt8] in run.count == 1 ? [UInt8(index(run.colour))] : [UInt8(index(run.colour) | 128)] + length(run.count) }
            ways[.paletteRuns] = [UInt8(128 + colours.count)] + palette + numbered
        }
        if colours.count <= 16 {
            let bits = colours.count == 2 ? 1 : colours.count <= 4 ? 2 : 4
            ways[.packed] = [UInt8(colours.count)] + palette + packed(pixels.map(index), width: width, bits: bits)
        }
        return ways[way] ?? ways.values.min { $0.count < $1.count }!
    }

    private func runs(of pixels: [UInt32]) -> [(colour: UInt32, count: Int)] {
        pixels.reduce(into: []) { runs, colour in
            if runs.last?.colour == colour { runs[runs.count - 1].count += 1 } else { runs.append((colour, 1)) }
        }
    }

    private func length(_ count: Int) -> [UInt8] { Array(repeating: 255, count: (count - 1) / 255) + [UInt8((count - 1) % 255)] }
}

/// Numbers side by side in bytes, the first in the heaviest bits, each line on whole bytes.
func packed(_ numbers: [Int], width: Int, bits: Int) -> [UInt8] {
    stride(from: 0, to: numbers.count, by: width).flatMap { line -> [UInt8] in
        var bytes = [UInt8](repeating: 0, count: (width * bits + 7) / 8)
        for x in 0..<width { bytes[x * bits / 8] |= UInt8(numbers[line + x] << (8 - bits - x * bits % 8)) }
        return bytes
    }
}

extension UInt32 {
    var blueFirst: [UInt8] { [UInt8(truncatingIfNeeded: self), UInt8(truncatingIfNeeded: self >> 8), UInt8(truncatingIfNeeded: self >> 16)] }
    var redFirst: [UInt8] { blueFirst.reversed() }
}
