import CoreGraphics
import Testing
@testable import RemoteScreenKit

@Suite(.timeLimit(.minutes(1))) struct PictureTests {
    private let desktop = Sample.desktop(width: 150, height: 100)

    /// The whole desktop, line after line.
    private var opening: [UInt8] { Speech.opening(width: 150, height: 100) + Speech.update(Speech.rectangle(desktop.everything, .raw, desktop.raw)) }

    @Test func `shows what it is sent`() async {
        let played = await Played(opening)
        #expect(played.picture == desktop)
        #expect(played.scene.size == CGSize(width: 150, height: 100))
        #expect(played.fault == nil)
    }

    @Test func `a part changes, and the rest stays`() async {
        var expected = desktop
        let part = Area(x: 70, y: 60, width: 7, height: 9), white = Array(repeating: UInt32(0xFF_FFFF), count: 63)
        expected.draw(white, in: part)
        #expect(await Played(opening + Speech.update(Speech.rectangle(part, .raw, expected.raw(part)))).picture == expected)
    }

    /// Down and right, up and left, over a part of itself.
    @Test(arguments: [(10, 10, 40, 50), (13, 17, 10, 10), (10, 10, 13, 17), (60, 20, 50, 20), (50, 20, 60, 20)])
    func `a part moves`(fromX: Int, fromY: Int, toX: Int, toY: Int) async {
        let target = Area(x: toX, y: toY, width: 45, height: 40)
        var expected = desktop
        expected.draw(desktop[Area(x: fromX, y: fromY, width: 45, height: 40)], in: target)
        let move = Speech.rectangle(target, .copy, UInt16(fromX).wire + UInt16(fromY).wire)
        #expect(await Played(opening + Speech.update(move)).picture == expected)
    }

    @Test func `a part that changes far from another is copied alone`() {
        var tiles = Tiles(width: 1366, height: 768)
        tiles.insert(Area(x: 8, y: 8, width: 8, height: 16))
        tiles.insert(Area(x: 1300, y: 750, width: 66, height: 18))
        tiles.insert(Area(x: 63, y: 200, width: 2, height: 1))
        #expect(tiles.areas == [
            Area(x: 0, y: 0, width: 64, height: 64), Area(x: 0, y: 192, width: 128, height: 64), Area(x: 1280, y: 704, width: 86, height: 64),
        ])
    }

    @Test func `the pictures that take turns all end up complete`() async {
        var expected = desktop
        var speech = opening
        for turn in 0..<12 {
            let part = Area(x: turn * 11, y: turn * 7, width: 9, height: 5)
            expected.draw(Array(repeating: UInt32(turn * 20), count: 45), in: part)
            speech += Speech.update(Speech.rectangle(part, .raw, expected.raw(part)))
        }
        #expect(await Played(speech).picture == expected)
    }

    @Test func `the picture on the screen is never drawn again while it is there`() throws {
        let canvas = try Canvas(width: 100, height: 80)
        var ring = PictureRing(), given: [Picture] = []
        let shown = try ring.picture(of: canvas, besides: nil)
        // Nobody else holds them: all could be taken again, but for this one and the last.
        for _ in 0..<9 { given.append(try ring.picture(of: canvas, besides: shown)) }
        #expect(!given.contains(shown))
        #expect(zip(given, given.dropFirst()).allSatisfy { $0 != $1 })
        #expect(Set(given.map { ObjectIdentifier($0.surface) }).count == 2)
    }

    @Test func `the line may cut anywhere`() async {
        let small = Sample.desktop(width: 9, height: 5)
        let speech = Speech.opening(width: 9, height: 5) + Speech.update(
            Speech.rectangle(small.everything, .raw, small.raw), Speech.rectangle(Area(x: 1, y: 1, width: 3, height: 2), .copy, [0, 4, 0, 2])
        )
        let expected = await Played(speech).picture
        #expect(expected != nil)
        for cut in 1..<speech.count { #expect(await Played(speech, cuts: [cut]).picture == expected, "coupé à \(cut)") }
        #expect(await Played(speech, cuts: Array(1..<speech.count)).picture == expected)
    }

    @Test func `one question, then one more for each picture`() async {
        let everything = ClientMessage.look(width: 150, height: 100, onlyChanges: false), changes = ClientMessage.look(width: 150, height: 100, onlyChanges: true)
        #expect(await Played(Speech.opening(width: 150, height: 100)).questions == [everything])
        #expect(await Played(opening).questions == [everything, changes])
        // Nothing changed after all, and QEMU says so.
        #expect(await Played(opening + Speech.update()).questions == [everything, changes, changes])
        // Not an answer: QEMU says it by itself, and a second question at once can stop it for good.
        let size = Speech.rectangle(Area(x: 0, y: 0, width: 150, height: 100), .sizeAndScreens, [1, 0, 0, 0] + Array(repeating: 0, count: 16))
        #expect(await Played(opening + Speech.update(size)).questions == [everything, changes])
    }

    @Test(arguments: [News.size, .sizeAndScreens]) func `the screen changes size`(news: News) async {
        let after = Sample.desktop(width: 200, height: 80)
        let screens = news == .size ? [] : [2, 0, 0, 0] + Array(repeating: UInt8(7), count: 32)
        let change = Speech.update(Speech.rectangle(Area(x: 0, y: 0, width: 200, height: 80), news, screens))

        // The old picture stays until there is another.
        let between = await Played(opening + change)
        #expect(between.picture == desktop)
        #expect(between.scene.size == CGSize(width: 150, height: 100))

        let played = await Played(opening + change + Speech.update(Speech.rectangle(after.everything, .raw, after.raw)))
        #expect(played.picture == after)
        #expect(played.scene.size == CGSize(width: 200, height: 80))
        #expect(played.questions.last == .look(width: 200, height: 80, onlyChanges: true))
    }

    @Test func `what was drawn before a change of size is still there after it`() async {
        let line = Area(x: 0, y: 0, width: 150, height: 1)
        let played = await Played(opening + Speech.update(Speech.rectangle(Area(x: 0, y: 0, width: 160, height: 90), .size)) + Speech.update(Speech.rectangle(line, .raw, desktop.raw(line))))
        #expect(played.picture == Sample(width: 160, height: 90) { x, y in x < 150 ? desktop.pixels[y * 150 + x] : 0 })
    }

    @Test func `fewer rectangles than announced`() async {
        let played = await Played(Speech.opening(width: 150, height: 100) + Speech.update(
            Speech.rectangle(desktop.everything, .raw, desktop.raw), Speech.rectangle(Area(x: 0, y: 0, width: 0, height: 0), .lastRectangle), announcing: 65535
        ))
        #expect(played.picture == desktop)
    }

    @Test func `bells, palettes and clipboards leave the picture alone`() async {
        let palette: [UInt8] = [1, 0, 0, 0, 0, 2] + Array(repeating: 9, count: 12)
        let clipboard: [UInt8] = [3, 0, 0, 0] + Speech.words("un texte copié sur la machine")
        let played = await Played(opening + [2, 2] + palette + clipboard + [2] + Speech.update())
        #expect(played.fault == nil)
        #expect(played.questions.count == 3)
    }

    @Test(arguments: Lie.all) func `a machine that lies ends the conversation`(lie: Lie) async {
        #expect(await Played(lie.speech).fault == .nonsense(lie.what))
    }
}

struct Lie: Sendable {
    let what: String
    let speech: [UInt8]

    init(_ what: String, _ speech: [UInt8]) { (self.what, self.speech) = (what, speech) }

    /// In a screen of 64 × 48.
    init(_ what: String, _ x: Int, _ y: Int, _ width: Int, _ height: Int, _ encoding: Int32, _ body: [UInt8] = []) {
        let rectangle = Speech.rectangle(Area(x: x, y: y, width: width, height: height), encoding, body)
        self.init(what, Speech.opening(width: 64, height: 48) + Speech.update(rectangle))
    }

    static let all = [
        Lie("un écran de 65535 × 65535", Speech.opening(width: 65535, height: 65535)),
        Lie("un écran de 0 × 48", Speech.opening(width: 0, height: 48)),
        Lie("un écran de 8192 × 8192", Speech.opening(width: 8192, height: 8192)),
        Lie("un écran de 9000 × 1", 0, 0, 9000, 1, -223),
        Lie("un rectangle hors de l’image", 60, 0, 5, 1, 0),
        Lie("un rectangle hors de l’image", 0, 65535, 1, 65535, 0),
        Lie("un rectangle hors de l’image", 0, 0, 9, 9, 1, [0, 60, 0, 0]),
        Lie("un rectangle codé d’une façon inconnue, 99", 0, 0, 9, 9, 99),
        Lie("un message inconnu, 77", Speech.opening(width: 64, height: 48) + [77]),
        Lie("un presse-papiers de 4294967295 octets", Speech.opening(width: 64, height: 48) + [3, 0, 0, 0, 255, 255, 255, 255]),
        Lie("un texte de 4294967295 octets", Speech.version + [1, 1] + UInt32(0).wire + Array(repeating: 1, count: 20) + [255, 255, 255, 255]),
    ]
}
