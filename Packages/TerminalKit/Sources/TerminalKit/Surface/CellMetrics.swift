import CoreText
import Foundation

/// The size of a cell, in whole pixels: letters stay crisp and lines join from one cell to the next.
struct CellMetrics: Equatable {
    let width: CGFloat
    let height: CGFloat
    /// From the top of the cell to the foot of the letters.
    let baseline: CGFloat
    /// The thickness of a thin line.
    let stroke: CGFloat
    let pixel: CGFloat

    init(font: CTFont, scale: CGFloat) {
        func pixels(_ length: CGFloat) -> CGFloat { max((length * scale).rounded(), 1) / scale }
        var letter: UniChar = 0x4D
        var glyph = CGGlyph()
        CTFontGetGlyphsForCharacters(font, &letter, &glyph, 1)
        let (ascent, descent) = (CTFontGetAscent(font), CTFontGetDescent(font))
        pixel = 1 / scale
        width = pixels(CTFontGetAdvancesForGlyphs(font, .horizontal, &glyph, nil, 1))
        // A little air between the lines, not so much that frames look stretched.
        height = pixels((ascent + descent) * 1.1)
        baseline = pixels((height - ascent - descent) / 2 + ascent)
        stroke = pixels(CTFontGetSize(font) / 13)
    }

    func size(_ columns: Int) -> CGSize { CGSize(width: CGFloat(columns) * width, height: height) }

    /// `nil` before the view has a size worth telling the machine.
    func grid(in area: CGSize, margin: CGFloat) -> GridSize? {
        let columns = (area.width - 2 * margin) / width
        let rows = (area.height - 2 * margin) / height
        guard columns >= 2, rows >= 1, columns.isFinite, rows.isFinite else { return nil }
        return GridSize(columns: Int(columns), rows: Int(rows))
    }
}
