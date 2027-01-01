import Foundation
import Testing
@testable import RemoteScreenKit

#if DEBUG
private let isOptimized = false
#else
private let isOptimized = true
#endif

/// How long a whole screen takes, from the bytes to a picture ready to be shown. Only says something once optimized:
/// `swift test -c release -Xswiftc -enable-testing --filter SpeedTests`
@Suite(.serialized, .enabled(if: isOptimized)) struct SpeedTests {
    private static let desktop = Sample.desktop(width: 1920, height: 1080)
    /// Everything moves and nothing repeats, like a film.
    private static let film = Sample(width: 1920, height: 1080) { x, y in
        UInt32((x * 3 + y) / 8 & 255) << 16 | UInt32((x + y * 5 + x * y / 700) / 6 & 255) << 8 | UInt32((x * x / 900 + y) & 255)
    }

    /// Cut as QEMU cuts it with little compression: 6144 pixels at most, 256 in width.
    private static func cut(_ sample: Sample) -> [Area] {
        stride(from: 0, to: sample.height, by: 24).flatMap { y in
            stride(from: 0, to: sample.width, by: 256).map { x in Area(x: x, y: y, width: min(256, sample.width - x), height: min(24, sample.height - y)) }
        }
    }

    private static func rectangles(_ encoding: Encoding, _ sample: Sample) -> [[UInt8]] {
        switch encoding {
        case .raw: return [Speech.rectangle(sample.everything, .raw, sample.raw)]
        case .copy: return [Speech.rectangle(Area(x: 0, y: 1, width: 1920, height: 1079), .copy, [0, 0, 0, 0])]
        case .hextile: return [HextileEncoder.rectangle(sample.everything, of: sample)]
        case .zrle: return [ZRLEEncoder().rectangle(sample.everything, of: sample)]
        case .tight:
            let encoder = TightEncoder()
            return cut(sample).map { encoder.rectangle($0, of: sample) }
        }
    }

    @Test(arguments: Encoding.allCases, [true, false]) func `a whole screen of 1920 × 1080`(encoding: Encoding, isFilm: Bool) async throws {
        try await measure("\(encoding), \(isFilm ? "film" : "bureau")", Self.rectangles(encoding, isFilm ? Self.film : Self.desktop))
    }

    @Test func `photos of 1920 × 1080`() async throws {
        try await measure("tight, film en photos", Self.cut(Self.film).map { TightEncoder.photo($0, of: Self.film, quality: 0.8) })
        try await measure("tight, film en une photo", [TightEncoder.photo(Self.film.everything, of: Self.film, quality: 0.8)])
    }

    /// A cursor that blinks must cost next to nothing.
    @Test func `one character of 1920 × 1080`() async throws {
        let place = Area(x: 700, y: 500, width: 16, height: 16)
        try await measure("tight, un caractère", [TightEncoder().rectangle(place, of: Self.desktop)])
    }

    private func measure(_ name: String, _ rectangles: [[UInt8]]) async throws {
        let opening = Speech.opening(width: 1920, height: 1080)
        let update = [0, 0] + UInt16(rectangles.count).wire + rectangles.joined()
        var times: [Duration] = []
        for _ in 0..<7 {
            let (output, mouth) = AsyncThrowingStream<Data, any Error>.makeStream()
            let stage = Stage()
            let conversation = Task { try await Conversation(output: output, password: "", outbox: Outbox(), stage: stage).hold() }
            // A first picture, so that the memory is there.
            mouth.yield(Data(opening + Speech.update(Speech.rectangle(Self.desktop.everything, .raw, Self.desktop.raw))))
            let first = await picture(on: stage, after: nil)
            // In pieces, as the line brings them.
            let pieces = stride(from: 0, to: update.count, by: 65_536).map { Data(update[$0..<min($0 + 65_536, update.count)]) }
            let start = ContinuousClock.now
            for piece in pieces { mouth.yield(piece) }
            _ = await picture(on: stage, after: first)
            times.append(ContinuousClock.now - start)
            conversation.cancel()
        }
        let best = times.sorted()[times.count / 2]
        print("mesure : \(name) : \(best.formatted(.units(allowed: [.milliseconds], fractionalPart: .show(length: 2)))), \(update.count / 1024) Kio")
        #expect(best < .milliseconds(100))
    }

    private func picture(on stage: Stage, after last: Picture?) async -> Picture? {
        for await _ in stage.changes { if let picture = stage.take().picture, picture != last { return picture } }
        return nil
    }
}
