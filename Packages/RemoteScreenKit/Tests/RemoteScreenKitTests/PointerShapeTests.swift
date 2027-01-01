import CoreGraphics
import Testing
@testable import RemoteScreenKit

@Suite(.timeLimit(.minutes(1))) struct PointerShapeTests {
    /// What the pointer is once the machine has said this, and what is drawn of it: 0xAARRGGBB.
    private func shape(_ area: Area, _ news: News, _ body: [UInt8], name: String = "QEMU (essai)") async -> (shape: PointerShape?, pixels: [UInt32], fault: Fault?) {
        let opening = Speech.version + [1, 1] + UInt32(0).wire + Speech.size(width: 64, height: 48, name: name)
        let played = await Played(opening + Speech.update(Speech.rectangle(area, news, body)))
        // Not a picture: it answers no question.
        #expect(played.questions.count == 1)
        return (played.scene.pointer, played.scene.pointer.map { drawn($0.image) } ?? [], played.fault)
    }

    private func drawn(_ image: CGImage) -> [UInt32] {
        var pixels = [UInt32](repeating: 0, count: image.width * image.height)
        let context = CGContext(
            data: &pixels, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        )!
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return pixels
    }

    /// Ten pixels wide: a line of its mask is two bytes.
    @Test func `pixels and a mask`() async {
        let red: [UInt8] = [0, 0, 255, 0]
        let told = await shape(Area(x: 2, y: 1, width: 10, height: 2), .pointerShape, Array(repeating: red, count: 20).flatMap { $0 } + [0b1010_0000, 0b0100_0000, 0, 0b1100_0000])
        #expect(told.shape?.tipX == 2 && told.shape?.tipY == 1)
        #expect(told.pixels.enumerated().filter { $0.element != 0 }.map(\.offset) == [0, 2, 9, 18, 19])
        #expect(Set(told.pixels) == [0, 0xFFFF_0000])
    }

    @Test func `QEMU puts blue first, and the protocol red`() async {
        let area = Area(x: 0, y: 0, width: 2, height: 1), body = Encoding.raw.rawValue.wire + [10, 20, 30, 255, 0, 0, 64, 128]
        #expect(await shape(area, .pointerShapeWithAlpha, body).pixels == [0xFF1E_140A, 0x8040_0000])
        #expect(await shape(area, .pointerShapeWithAlpha, body, name: "Autre").pixels == [0xFF0A_141E, 0x8000_0040])
    }

    @Test func `colours that were not dimmed by their alpha`() async {
        let told = await shape(Area(x: 0, y: 0, width: 1, height: 1), .pointerShapeWithAlpha, Encoding.raw.rawValue.wire + [0, 0, 255, 128])
        #expect(told.pixels == [0x8080_0000])
    }

    @Test func `a pointer that is hidden`() async {
        #expect(await shape(Area(x: 0, y: 0, width: 0, height: 0), .pointerShape, []).shape == nil)
        #expect(await shape(Area(x: 0, y: 0, width: 8, height: 1), .pointerShape, Array(repeating: 255, count: 32) + [0]).shape == nil)
        #expect(await shape(Area(x: 0, y: 0, width: 0, height: 0), .pointerShapeWithAlpha, Encoding.raw.rawValue.wire).fault == nil)
    }

    @Test func `a pointer larger than any`() async {
        #expect(await shape(Area(x: 0, y: 0, width: 513, height: 1), .pointerShape, []).fault == .nonsense("un pointeur de 513 × 1"))
        #expect(await shape(Area(x: 0, y: 0, width: 1, height: 65535), .pointerShapeWithAlpha, Encoding.raw.rawValue.wire).fault == .nonsense("un pointeur de 1 × 65535"))
    }

    @Test func `a tip outside of its pointer`() async {
        #expect(await shape(Area(x: 900, y: 900, width: 2, height: 1), .pointerShapeWithAlpha, Encoding.raw.rawValue.wire + Array(repeating: 255, count: 8)).shape?.tipX == 1)
    }

    @Test func `what the machine wants of this side`() async {
        let none = Area(x: 0, y: 0, width: 64, height: 48), one = Area(x: 1, y: 0, width: 64, height: 48)
        let first = await Played(Speech.opening(width: 64, height: 48) + Speech.update(Speech.rectangle(none, .pointerMotion), Speech.rectangle(none, .scanCodes), Speech.rectangle(none, .locks, [0xF6])))
        #expect(first.scene.wantsMoves && first.scene.takesScanCodes && first.scene.locks == [.num, .caps])
        #expect(await !Played(Speech.opening(width: 64, height: 48) + Speech.update(Speech.rectangle(none, .pointerMotion), Speech.rectangle(one, .pointerMotion))).scene.wantsMoves)
    }
}
