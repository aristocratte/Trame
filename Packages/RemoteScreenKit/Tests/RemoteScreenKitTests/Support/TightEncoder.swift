import CoreGraphics
import Foundation
import ImageIO
@testable import RemoteScreenKit

/// Writes a picture the way of Tight, with the way it is told to use and the stream QEMU uses for it.
final class TightEncoder {
    enum Way: CaseIterable { case shortest, copy, palette, slope }
    private var streams = (0..<4).map { _ in Deflater() }

    func rectangle(_ area: Area, of sample: Sample, _ way: Way = .shortest, resetting: Bool = false) -> [UInt8] {
        let pixels = sample[area], colours = Array(Set(pixels)).sorted()
        var control: UInt8 = 0
        if resetting {
            control = 0b1111
            streams = streams.map { _ in Deflater() }
        }
        let body: [UInt8]
        switch way {
        case .shortest where colours.count == 1: body = [control | 0x80] + colours[0].redFirst
        case .palette where colours.count <= 256, .shortest where colours.count <= 256:
            let numbers = pixels.map { colours.firstIndex(of: $0)! }
            let isTwo = colours.count <= 2
            body = [control | (isTwo ? 0x50 : 0x60), 1, UInt8(colours.count - 1)] + colours.flatMap(\.redFirst)
                + pressed(isTwo ? packed(numbers, width: area.width, bits: 1) : numbers.map(UInt8.init), stream: isTwo ? 1 : 2)
        case .slope: body = [control | 0x70, 2] + pressed(slope(pixels.map(\.redFirst), width: area.width), stream: 3)
        default: body = [control] + pressed(pixels.flatMap(\.redFirst), stream: 0)
        }
        return Speech.rectangle(area, .tight, body)
    }

    static func photo(_ area: Area, of sample: Sample, quality: Double = 1) -> [UInt8] {
        let jpeg = jpeg(sample[area], width: area.width, height: area.height, quality: quality)
        return Speech.rectangle(area, .tight, [0x90] + compact(jpeg.count) + jpeg)
    }

    static func jpeg(_ pixels: [UInt32], width: Int, height: Int, quality: Double) -> [UInt8] {
        let bytes = Data(pixels.flatMap { $0.blueFirst + [255] })
        let image = CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: [.byteOrder32Little, CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue)], provider: CGDataProvider(data: bytes as CFData)!,
            decode: nil, shouldInterpolate: false, intent: .defaultIntent
        )!
        let data = NSMutableData()
        let file = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil)!
        CGImageDestinationAddImage(file, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        precondition(CGImageDestinationFinalize(file))
        return Array(data as Data)
    }

    static func compact(_ count: Int) -> [UInt8] {
        if count < 0x80 { return [UInt8(count)] }
        if count < 0x4000 { return [UInt8(count & 0x7F | 0x80), UInt8(count >> 7)] }
        return [UInt8(count & 0x7F | 0x80), UInt8(count >> 7 & 0x7F | 0x80), UInt8(count >> 14)]
    }

    private func pressed(_ bytes: [UInt8], stream: Int) -> [UInt8] {
        if bytes.count < 12 { return bytes }
        let pressed = streams[stream].deflate(bytes)
        return Self.compact(pressed.count) + pressed
    }

    private func slope(_ pixels: [[UInt8]], width: Int) -> [UInt8] {
        func value(_ x: Int, _ y: Int, _ part: Int) -> Int { x < 0 || y < 0 ? 0 : Int(pixels[y * width + x][part]) }
        return pixels.indices.flatMap { index in
            let (x, y) = (index % width, index / width)
            return (0..<3).map { part in
                let expected = min(max(value(x - 1, y, part) + value(x, y - 1, part) - value(x - 1, y - 1, part), 0), 255)
                return UInt8(truncatingIfNeeded: value(x, y, part) - expected)
            }
        }
    }
}
