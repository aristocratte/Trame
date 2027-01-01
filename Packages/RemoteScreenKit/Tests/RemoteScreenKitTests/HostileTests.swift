import CoreGraphics
import Foundation
import Testing
@testable import RemoteScreenKit

/// A machine that lies, is broken, or wants to do harm. The conversation ends with a reason, or goes on: nothing else.
@Suite(.timeLimit(.minutes(2))) struct HostileTests {
    /// The same numbers at each run: what fails once fails again.
    private struct Dice: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var mixed = (state ^ state >> 30) &* 0xBF58_476D_1CE4_E5B9
            mixed = (mixed ^ mixed >> 27) &* 0x94D0_49BB_1331_11EB
            return mixed ^ mixed >> 31
        }
    }

    private static let screen = Area(x: 0, y: 0, width: 80, height: 70)

    private func fault(_ encoding: Encoding, _ body: [UInt8], in area: Area = screen) async -> Fault? {
        await Played(Speech.opening(width: 80, height: 70) + Speech.update(Speech.rectangle(area, encoding, body))).fault
    }

    @Test func `a stream that becomes far more than its rectangle`() async {
        // A megabyte of zeros is a kilobyte once compressed.
        let bomb = Deflater(level: 9).deflate(Array(repeating: 0, count: 1 << 20))
        #expect(await fault(.zrle, UInt32(bomb.count).wire + bomb) == .nonsense("un rectangle qui déborde"))
        #expect(await fault(.tight, [0] + TightEncoder.compact(bomb.count) + bomb) == .nonsense("un rectangle qui déborde"))
    }

    @Test func `a stream that becomes less than its rectangle`() async {
        let short = Deflater().deflate([0, 1, 2])
        #expect(await fault(.zrle, UInt32(short.count).wire + short) == .nonsense("un rectangle trop court"))
        #expect(await fault(.tight, [0] + TightEncoder.compact(short.count) + short) == .nonsense("un rectangle trop court"))
        #expect(await fault(.zrle, UInt32(0).wire) == .nonsense("un rectangle trop court"))
    }

    @Test func `a stream that is none`() async {
        #expect(await fault(.zrle, UInt32(8).wire + Array(repeating: 0xFF, count: 8)) == .nonsense("un flux compressé abîmé"))
        #expect(await fault(.tight, [0, 8] + Array(repeating: 0xFF, count: 8)) == .nonsense("un flux compressé abîmé"))
    }

    @Test func `a length that nothing needs`() async {
        #expect(await fault(.zrle, UInt32.max.wire) == .nonsense("un rectangle de 4294967295 octets"))
    }

    @Test func `squares of a kind that does not exist`() async {
        func pressed(_ bytes: [UInt8]) -> [UInt8] { let pressed = Deflater().deflate(bytes); return UInt32(pressed.count).wire + pressed }
        for kind in [17, 127, 129] as [UInt8] { #expect(await fault(.zrle, pressed([kind])) == .nonsense("un carré d’une sorte inconnue, \(kind)")) }
        // A run that never ends.
        #expect(await fault(.zrle, pressed([128, 1, 2, 3] + Array(repeating: 255, count: 5000))) == .nonsense("un carré qui déborde"))
        #expect(await fault(.tight, [0xA0]) == .nonsense("un rectangle d’une sorte inconnue, 10"))
        #expect(await fault(.tight, [0x40, 3]) == .nonsense("un filtre inconnu, 3"))
        // Three pixels wide, from the last column of a square.
        #expect(await fault(.hextile, [0b1010, 1, 2, 3, 0, 1, 0xF0, 0x20]) == .nonsense("un carré qui déborde"))
    }

    @Test func `a number without a colour is black`() async {
        let area = Area(x: 0, y: 0, width: 4, height: 1)
        let pressed = Deflater().deflate([3, 9, 9, 9, 9, 9, 9, 9, 9, 9, 0b0001_1011])
        let played = await Played(Speech.opening(width: 4, height: 1) + Speech.update(Speech.rectangle(area, .zrle, UInt32(pressed.count).wire + pressed)))
        #expect(played.picture?.pixels == [0x09_0909, 0x09_0909, 0x09_0909, 0])
    }

    @Test func `a photo that is not the size of its rectangle, or no photo`() async {
        let small = TightEncoder.jpeg(Array(repeating: 0, count: 64), width: 8, height: 8, quality: 1)
        func body(_ bytes: [UInt8]) -> [UInt8] { [0x90] + TightEncoder.compact(bytes.count) + bytes }
        for bytes in [small, Array("GIF89a".utf8), [], Array(small.prefix(20)), [0xFF, 0xD8, 0xFF]] { #expect(await fault(.tight, body(bytes)) == .nonsense("une photo abîmée")) }
        // One that says it is immense.
        var immense = small
        let start = immense.indices.first { immense[$0] == 0xFF && [0xC0, 0xC2].contains(immense[$0 + 1]) }!
        immense.replaceSubrange(start + 5..<start + 9, with: [255, 255, 255, 255])
        #expect(await fault(.tight, body(immense)) == .nonsense("une photo abîmée"))
    }

    @Test func `rectangles of nothing`() async {
        let nothing = Area(x: 80, y: 70, width: 0, height: 0), line = Area(x: 0, y: 3, width: 0, height: 9)
        for area in [nothing, line] {
            let bodies: [(Encoding, [UInt8])] = [(.raw, []), (.copy, [0, 0, 0, 0]), (.hextile, []), (.tight, [0x80, 1, 2, 3]), (.tight, [0]), (.tight, [0x40, 1, 0, 1, 2, 3])]
            for (encoding, body) in bodies { #expect(await fault(encoding, body, in: area) == nil) }
            let pressed = Deflater().deflate([])
            #expect(await fault(.zrle, UInt32(pressed.count).wire + pressed, in: area) == nil)
        }
    }

    @Test(arguments: 0..<8) func `noise never does any harm`(seed: UInt64) async {
        var dice = Dice(state: seed)
        let opening = Speech.opening(width: 80, height: 70)
        for _ in 0..<150 {
            let noise = (0..<Int.random(in: 1...600, using: &dice)).map { _ in UInt8.random(in: 0...255, using: &dice) }
            // From the first byte, then once the door is open, then as the body of each kind of rectangle.
            _ = await Played(noise)
            _ = await Played(opening + noise)
            // Also what only this side has a reason to say.
            for number in Encoding.allCases.map(\.rawValue) + News.allCases.map(\.rawValue) + Wish.allCases.map(\.rawValue) {
                let area = Area(x: Int.random(in: 0...79, using: &dice), y: Int.random(in: 0...69, using: &dice), width: Int.random(in: 0...40, using: &dice), height: Int.random(in: 0...40, using: &dice))
                _ = await Played(opening + Speech.update(Speech.rectangle(area, number, noise)))
            }
        }
    }

    @Test(arguments: 0..<8) func `a speech with a few wrong bytes does no harm either`(seed: UInt64) async {
        var dice = Dice(state: seed + 100)
        let sample = Sample.desktop(width: 80, height: 70)
        let (tight, zrle) = (TightEncoder(), ZRLEEncoder())
        let speech = Speech.opening(width: 80, height: 70) + Speech.update(
            HextileEncoder.rectangle(Self.screen, of: sample), zrle.rectangle(Self.screen, of: sample), tight.rectangle(Self.screen, of: sample, .copy),
            tight.rectangle(Self.screen, of: sample, .slope), TightEncoder.photo(Self.screen, of: sample, quality: 0.5)
        )
        for _ in 0..<60 {
            var broken = speech
            for _ in 0..<Int.random(in: 1...6, using: &dice) { broken[Int.random(in: 0..<broken.count, using: &dice)] = UInt8.random(in: 0...255, using: &dice) }
            _ = await Played(broken)
        }
    }

    @Test func `a machine that talks without end takes no memory`() async {
        // A million bells and half a million changes of locks, in pieces.
        let (output, mouth) = AsyncThrowingStream<Data, any Error>.makeStream()
        mouth.yield(Data(Speech.opening(width: 80, height: 70)))
        let locks = Speech.update(Speech.rectangle(Self.screen, .locks, [1]))
        let piece = Data(Array(repeating: 2, count: 10_000) + Array(repeating: locks, count: 1000).joined())
        for _ in 0..<100 { mouth.yield(piece) }
        mouth.finish()
        let outbox = Outbox(), stage = Stage()
        await #expect(throws: Wire.HungUp.self) { try await Conversation(output: output, password: "", outbox: outbox, stage: stage).hold() }
        // The greeting, the format, the encodings and one question: nothing that came was an answer.
        #expect(outbox.takeAll().count == 6)
    }
}
