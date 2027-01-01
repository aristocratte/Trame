import CoreGraphics
import Testing
@testable import RemoteScreenKit

/// The same picture, sent in every way there is.
@Suite(.timeLimit(.minutes(1))) struct EncodingTests {
    private static let desktop = Sample.desktop(width: 203, height: 131)
    private var desktop: Sample { Self.desktop }

    /// Cut so that squares are incomplete on the right and at the bottom, and streams go from one rectangle to the next.
    private static let parts = [Area(x: 0, y: 0, width: 203, height: 70), Area(x: 0, y: 70, width: 77, height: 61), Area(x: 77, y: 70, width: 126, height: 61)]

    private func played(_ rectangles: [[UInt8]], cuts: [Int] = []) async -> Played {
        var speech = Speech.opening(width: desktop.width, height: desktop.height)
        for rectangle in rectangles { speech += Speech.update(rectangle) }
        return await Played(speech, cuts: cuts)
    }

    @Test func hextile() async {
        let played = await played(Self.parts.map { HextileEncoder.rectangle($0, of: desktop) })
        #expect(played.picture == desktop)
        #expect(played.fault == nil)
    }

    @Test(arguments: ZRLEEncoder.Way.allCases) func `ZRLE, each kind of square`(way: ZRLEEncoder.Way) async {
        let encoder = ZRLEEncoder()
        let played = await played(Self.parts.map { encoder.rectangle($0, of: desktop, way) })
        #expect(played.picture == desktop)
        #expect(played.fault == nil)
    }

    @Test(arguments: TightEncoder.Way.allCases) func `Tight, each filter`(way: TightEncoder.Way) async {
        let encoder = TightEncoder()
        // The second time, the streams start again from nothing.
        let sent = Self.parts.map { encoder.rectangle($0, of: desktop, way) } + Self.parts.map { encoder.rectangle($0, of: desktop, way, resetting: true) }
        let played = await played(sent)
        #expect(played.picture == desktop)
        #expect(played.fault == nil)
    }

    /// One colour, two, four, sixteen, and enough for each way of ZRLE and Tight to change its mind.
    @Test(arguments: [1, 2, 3, 4, 5, 16, 17, 100, 127, 128, 200, 256, 257]) func `any number of colours`(count: Int) async {
        let sample = Sample(width: 70, height: 66) { x, y in UInt32(((x * 31 + y * 17) / 3 % count) * 65_793 / 2 + 7) }
        let (tight, zrle) = (TightEncoder(), ZRLEEncoder())
        for rectangle in [tight.rectangle(sample.everything, of: sample), zrle.rectangle(sample.everything, of: sample), HextileEncoder.rectangle(sample.everything, of: sample)] {
            #expect(await Played(Speech.opening(width: 70, height: 66) + Speech.update(rectangle)).picture == sample)
        }
    }

    @Test(arguments: [(1, 1), (1, 9), (3, 1), (5, 2), (12, 1), (8, 1), (9, 3)]) func `rectangles too small to be worth compressing`(width: Int, height: Int) async {
        let sample = Sample(width: width, height: height) { x, y in UInt32(x * 40 + y * 9000) }
        for way in TightEncoder.Way.allCases {
            #expect(await Played(Speech.opening(width: width, height: height) + Speech.update(TightEncoder().rectangle(sample.everything, of: sample, way))).picture == sample)
        }
    }

    @Test func `a photo is close to what it shows`() async throws {
        let sample = Sample(width: 90, height: 50) { x, y in UInt32(x * 2 + 40) << 16 | UInt32(y * 4 + 20) << 8 | UInt32(200 - x) }
        let area = Area(x: 13, y: 7, width: 64, height: 40)
        let picture = try #require(await Played(Speech.opening(width: 90, height: 50) + Speech.update(TightEncoder.photo(area, of: sample))).picture)
        let worst = zip(picture[area], sample[area]).map { shown, sent in zip(shown.blueFirst, sent.blueFirst).map { abs(Int($0) - Int($1)) }.max()! }.max()!
        #expect(worst <= 4)
        #expect(picture.pixels.enumerated().allSatisfy { index, pixel in
            let (x, y) = (index % 90, index / 90)
            return pixel == 0 || (13..<77).contains(x) && (7..<47).contains(y)
        })
    }

    @Test func `the line may cut anywhere, whatever the encoding`() async {
        let small = Sample(width: 19, height: 17) { x, y in x < 9 ? [0x10_2030, 0xF0_F0F0, 0xF2_682A][(x * y) % 3] : UInt32(x * 9 + y) }
        let (tight, zrle) = (TightEncoder(), ZRLEEncoder())
        let halves = [Area(x: 0, y: 0, width: 19, height: 9), Area(x: 0, y: 9, width: 19, height: 8)]
        let speech = Speech.opening(width: 19, height: 17) + Speech.update(
            HextileEncoder.rectangle(small.everything, of: small), tight.rectangle(halves[0], of: small), zrle.rectangle(halves[1], of: small), TightEncoder.photo(halves[0], of: small),
            tight.rectangle(halves[0], of: small, .slope), tight.rectangle(halves[1], of: small, .copy), zrle.rectangle(halves[0], of: small, .runs)
        )
        for cut in 1..<speech.count { #expect(await Played(speech, cuts: [cut]).picture == small, "coupé à \(cut)") }
        #expect(await Played(speech, cuts: Array(1..<speech.count)).picture == small)
    }
}
