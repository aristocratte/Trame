import AppKit
import CoreText

/// SF Mono at one size, what the other fonts of the Mac lend it for the letters it lacks, and the inks it is drawn in.
///
/// A machine can write a million different letters, in millions of colours: those of the last screens are kept, no more.
@MainActor
final class Typeface {
    /// How one letter is drawn.
    enum Figure {
        /// In one of the fonts, a little to the right when it is narrower than its columns.
        case glyph(CGGlyph, font: Int, indent: CGFloat)
        /// Put together from several scalars.
        case line(CTLine, scale: CGFloat, indent: CGFloat)
        /// Drawn here, for a cell whose corner is at zero.
        case shape(Shape)
    }

    private struct Request: Hashable {
        let letter: String
        let columns: Int
        let face: Int
    }

    let metrics: CellMetrics
    /// The regular, bold, italic and bold italic SF Mono, then those that were lent.
    private var fonts: [CTFont]
    private let ascii: [[CGGlyph]]
    private var figures: [Request: Figure] = [:]
    private var inks: [RGB: CGColor] = [:]
    /// How many letters were met for the first time. Each one takes a while.
    private(set) var discoveries = 0

    init(size: CGFloat, scale: CGFloat) {
        let upright = [NSFont.Weight.regular, .bold].map { NSFont.monospacedSystemFont(ofSize: size, weight: $0) }
        let slanted = upright.map { NSFont(descriptor: $0.fontDescriptor.withSymbolicTraits($0.fontDescriptor.symbolicTraits.union(.italic)), size: size) ?? $0 }
        fonts = upright + slanted
        ascii = fonts.map { font in
            let letters = (0..<128).map { UniChar($0) }
            var glyphs = [CGGlyph](repeating: 0, count: 128)
            CTFontGetGlyphsForCharacters(font, letters, &glyphs, 128)
            return glyphs
        }
        metrics = CellMetrics(font: upright[0], scale: scale)
    }

    func face(_ traits: Traits) -> Int { (traits.contains(.bold) ? 1 : 0) + (traits.contains(.italic) ? 2 : 0) }
    func font(_ number: Int) -> CTFont { fonts[number] }
    func glyph(_ letter: Unicode.Scalar, _ face: Int) -> CGGlyph { ascii[face][Int(letter.value)] }
    /// Pictures rather than outlines: emoji.
    func isColored(_ font: Int) -> Bool { font >= ascii.count && CTFontGetSymbolicTraits(fonts[font]).contains(.traitColorGlyphs) }

    /// Before an image, never in the middle of one: the numbers of the fonts change.
    func makeRoom() {
        if figures.count > 8192 || fonts.count > 256 {
            figures.removeAll(keepingCapacity: true)
            fonts.removeLast(fonts.count - ascii.count)
        }
        if inks.count > 4096 { inks.removeAll(keepingCapacity: true) }
    }

    func ink(_ color: RGB) -> CGColor {
        if let ink = inks[color] { return ink }
        let ink = CGColor(srgbRed: CGFloat(color.red) / 255, green: CGFloat(color.green) / 255, blue: CGFloat(color.blue) / 255, alpha: 1)
        inks[color] = ink
        return ink
    }

    func figure(_ letter: String, columns: Int, face: Int) -> Figure {
        let request = Request(letter: letter, columns: columns, face: face)
        if let figure = figures[request] { return figure }
        discoveries += 1
        let figure = shape(request) ?? glyph(request) ?? line(request)
        figures[request] = figure
        return figure
    }
}

// Letters met for the first time.
extension Typeface {
    private func shape(_ request: Request) -> Figure? {
        guard let letter = request.letter.unicodeScalars.first, request.letter.unicodeScalars.count == 1 else { return nil }
        return Shape(letter, in: CGRect(origin: .zero, size: metrics.size(request.columns)), stroke: metrics.stroke, pixel: metrics.pixel).map(Figure.shape)
    }

    private func glyph(_ request: Request) -> Figure? {
        guard request.letter.unicodeScalars.count == 1 else { return nil }
        let (units, wanted) = (Array(request.letter.utf16), request.letter.asText)
        var glyphs = [CGGlyph](repeating: 0, count: units.count)
        var font = fonts[request.face]
        if !CTFontGetGlyphsForCharacters(font, units, &glyphs, units.count) {
            font = CTFontCreateForString(font, wanted as CFString, CFRange(location: 0, length: wanted.utf16.count))
            guard CTFontGetGlyphsForCharacters(font, units, &glyphs, units.count) else { return nil }
        }
        let (width, room) = (CTFontGetAdvancesForGlyphs(font, .horizontal, glyphs, nil, 1), metrics.size(request.columns).width)
        guard width > room * 1.02 else { return .glyph(glyphs[0], font: number(of: font), indent: font == fonts[request.face] ? 0 : (room - width) / 2) }
        // By steps, so that a few sizes serve for all.
        let scale = max((room / width * 16).rounded(.down), 1) / 16
        let smaller = CTFontCreateCopyWithAttributes(font, CTFontGetSize(font) * scale, nil, nil)
        return .glyph(glyphs[0], font: number(of: smaller), indent: (room - width * scale) / 2)
    }

    private func line(_ request: Request) -> Figure {
        let words = NSAttributedString(string: request.letter.asText, attributes: [
            .font: fonts[request.face], NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
        ])
        let line = CTLineCreateWithAttributedString(words)
        let (width, room) = (CTLineGetTypographicBounds(line, nil, nil, nil), metrics.size(request.columns).width)
        let scale = width > room * 1.02 ? room / width : 1
        return .line(line, scale: scale, indent: (room - width * scale) / 2)
    }

    private func number(of font: CTFont) -> Int {
        if let known = fonts.firstIndex(where: { CFEqual($0, font) }) { return known }
        fonts.append(font)
        return fonts.count - 1
    }
}

extension String {
    /// ✔ and ▶ are letters unless the program asks for the emoji. The system would choose the emoji.
    fileprivate var asText: String {
        guard unicodeScalars.count == 1, let letter = unicodeScalars.first, letter.properties.isEmoji, !letter.properties.isEmojiPresentation else { return self }
        return self + "\u{FE0E}"
    }
}
