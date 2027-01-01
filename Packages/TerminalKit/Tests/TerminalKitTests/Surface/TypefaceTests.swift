import CoreText
import Foundation
import Testing
@testable import TerminalKit

@MainActor
struct TypefaceTests {
    private let typeface = Typeface(size: 13, scale: 2)

    @Test func `a cell is made of whole pixels, at any size of letters`() {
        for scale in [1.0, 2] {
            for size in 9...24 {
                let metrics = Typeface(size: CGFloat(size), scale: scale).metrics
                for length in [metrics.width, metrics.height, metrics.baseline, metrics.stroke] { #expect((length * scale).rounded() == length * scale) }
                #expect(metrics.height > metrics.width * 1.8 && metrics.height < metrics.width * 2.4)
                #expect(metrics.baseline < metrics.height)
            }
        }
    }

    @Test func `a grid has room for its letters, or is not one yet`() {
        let metrics = typeface.metrics
        #expect(metrics.grid(in: CGSize(width: 80 * metrics.width + 24, height: 24 * metrics.height + 24), margin: 12) == GridSize(columns: 80, rows: 24))
        #expect(metrics.grid(in: CGSize(width: 80 * metrics.width - 1, height: 24 * metrics.height), margin: 0) == GridSize(columns: 79, rows: 24))
        for size in [CGSize.zero, CGSize(width: 10, height: 500), CGSize(width: 500, height: 10), CGSize(width: CGFloat.infinity, height: 100)] {
            #expect(metrics.grid(in: size, margin: 0) == nil)
        }
    }

    @Test func `letters of other fonts stay in their columns`() {
        for (letter, columns) in [("漢", 2), ("👍", 2), ("❤\u{FE0F}", 1), ("🇫🇷", 2), ("✔", 1), ("﷽", 1), ("한", 2)] {
            switch typeface.figure(letter, columns: columns, face: 0) {
            case .glyph(let glyph, let font, let indent):
                var glyph = glyph
                let width = CTFontGetAdvancesForGlyphs(typeface.font(font), .horizontal, &glyph, nil, 1)
                #expect(indent >= -0.2 && indent + width <= CGFloat(columns) * typeface.metrics.width + 0.2, "\(letter)")
            case .line(let line, let scale, let indent):
                #expect(indent >= -0.2 && indent + CTLineGetTypographicBounds(line, nil, nil, nil) * scale <= CGFloat(columns) * typeface.metrics.width + 0.2, "\(letter)")
            case .shape: Issue.record("\(letter) is not a drawing")
            }
        }
    }

    @Test func `a letter is looked for once, and forgotten among thousands of others`() {
        _ = typeface.figure("漢", columns: 2, face: 0)
        _ = typeface.figure("漢", columns: 2, face: 0)
        #expect(typeface.discoveries == 1)
        for value in 0x4E00..<0x4E00 + 9000 { _ = typeface.figure(String(Unicode.Scalar(UInt32(value))!), columns: 2, face: 0) }
        let known = typeface.discoveries
        typeface.makeRoom()
        _ = typeface.figure("漢", columns: 2, face: 0)
        #expect(typeface.discoveries == known + 1)
    }

    /// Letters never met before take a while: a machine that sends nothing else must not stop the window.
    @Test func `an image is not made longer than the eye can bear`() throws {
        let context = try #require(CGContext(data: nil, width: 400, height: 40, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let colors = Colors(text: RGB(red: 9, green: 9, blue: 9), background: RGB(red: 0, green: 0, blue: 0), cursor: RGB(red: 0, green: 0, blue: 0), selection: RGB(red: 0, green: 0, blue: 0), palette: [])
        let letters = (0x4E00..<0x4E00 + 400).map { String(Unicode.Scalar($0)!) }.joined()
        let line = Bench(800, 1, letters).screen.page.lines[0]
        var first = GridPainter(context: context, typeface: typeface, colors: colors)
        #expect(!first.isTired)
        first.add(line, columns: 800, at: .zero)
        #expect(first.isTired)
        first.paint()
        // The same letters again cost nothing.
        var second = GridPainter(context: context, typeface: typeface, colors: colors)
        second.add(line, columns: 800, at: .zero)
        #expect(!second.isTired)
    }
}
