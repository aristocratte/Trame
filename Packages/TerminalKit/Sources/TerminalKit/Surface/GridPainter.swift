import CoreText
import Foundation

/// How the cursor stands in its row.
struct CursorMark: Equatable {
    var columns: Range<Int>
    var shape: CursorShape
    /// The keyboard goes elsewhere: only its outline shows.
    var isHollow: Bool

    /// The letter under it is then written in the colour of the ground.
    var coveredColumns: Range<Int>? { shape == .block && !isHollow ? columns : nil }
}

/// Draws lines of the terminal. Lines are added, then painted together: all that has the same colour goes in one stroke, wherever it stands on the screen.
@MainActor
struct GridPainter {
    let context: CGContext
    let typeface: Typeface
    let colors: Colors
    let isReversed: Bool

    private struct Lettering: Hashable {
        let ink: RGB
        let font: Int
    }

    private struct Letters {
        let lettering: Lettering
        var glyphs: [CGGlyph] = []
        var places: [CGPoint] = []

        /// Core Text counts upwards: its letters are turned over, and so are their places.
        mutating func add(_ glyph: CGGlyph, x: CGFloat, baseline: CGFloat) {
            glyphs.append(glyph)
            places.append(CGPoint(x: x, y: -baseline))
        }
    }

    /// From the bottom up: what is behind the letters, what is drawn with them, the letters, then what no batch can hold.
    private var grounds: [RGB: [CGRect]] = [:]
    private var fills: [RGB: [CGRect]] = [:]
    private var letters: [Letters] = []
    private var batches: [Lettering: Int] = [:]
    private var curves: [RGB: [CGPath]] = [:]
    private var words: [(line: CTLine, ink: RGB, scale: CGFloat, place: CGPoint)] = []
    private var marks: [CGRect] = []

    private let discoveries: Int
    private var slowOnes = 0

    init(context: CGContext, typeface: Typeface, colors: Colors, isReversed: Bool = false) {
        (self.context, self.typeface, self.colors, self.isReversed) = (context, typeface, colors, isReversed)
        typeface.makeRoom()
        discoveries = typeface.discoveries
    }

    /// A letter never met before takes a thousand times longer than another, and an emoji too, every time. A machine that fills the screen with them
    /// would stop the window: the lines that are left wait for the next image.
    var isTired: Bool { typeface.discoveries - discoveries + slowOnes > 300 }

    private var metrics: CellMetrics { typeface.metrics }
    var background: RGB { isReversed ? colors.text : colors.background }

    func paint() {
        for (color, rectangles) in grounds { fill(rectangles, color) }
        for (color, rectangles) in fills { fill(rectangles, color) }
        context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        for batch in letters {
            context.setFillColor(typeface.ink(batch.lettering.ink))
            CTFontDrawGlyphs(typeface.font(batch.lettering.font), batch.glyphs, batch.places, batch.glyphs.count, context)
        }
        for (color, paths) in curves {
            context.setFillColor(typeface.ink(color))
            for path in paths { context.addPath(path) }
            context.fillPath()
        }
        for word in words {
            context.setFillColor(typeface.ink(word.ink))
            context.textMatrix = CGAffineTransform(scaleX: word.scale, y: -word.scale)
            context.textPosition = word.place
            CTLineDraw(word.line, context)
        }
        fill(marks, colors.cursor)
    }

    private func fill(_ rectangles: [CGRect], _ color: RGB) {
        guard !rectangles.isEmpty else { return }
        context.setFillColor(typeface.ink(color))
        context.fill(rectangles)
    }
}

// Lines.
extension GridPainter {
    /// Letters that follow each other and look the same.
    private struct Run {
        var columns: Range<Int>
        let pen: Pen
        let state: State
        let look: Look
    }

    private enum State {
        case plain, marked, underCursor
    }

    mutating func add(_ line: Line, columns: Int, at origin: CGPoint, marked: Range<Int>? = nil, cursor: CursorMark? = nil) {
        if let marked { grounds[colors.selection, default: []].append(cell(marked, origin)) }
        for run in runs(of: line, columns: columns, marked: marked, covered: cursor?.coveredColumns) {
            if run.state != .marked, run.look.ground != background { grounds[run.look.ground, default: []].append(cell(run.columns, origin)) }
            if !run.pen.traits.contains(.hidden) { addLetters(run, of: line, at: origin) }
            addStrokes(run, at: origin)
        }
        if let cursor { add(cursor, at: origin) }
    }

    private func runs(of line: Line, columns: Int, marked: Range<Int>?, covered: Range<Int>?) -> [Run] {
        var runs: [Run] = []
        for column in 0..<min(columns, line.cells.count) {
            let pen = line.cells[column].pen
            let state: State = covered?.contains(column) == true ? .underCursor : marked?.contains(column) == true ? .marked : .plain
            if let last = runs.last, last.state == state, last.pen == pen {
                runs[runs.count - 1].columns = last.columns.lowerBound..<column + 1
                continue
            }
            let look = switch state {
            case .plain: colors.look(of: pen, isReversed: isReversed)
            case .marked: colors.markedLook(of: pen)
            case .underCursor: colors.cursorLook
            }
            runs.append(Run(columns: column..<column + 1, pen: pen, state: state, look: look))
        }
        return runs
    }

    private func cell(_ columns: Range<Int>, _ origin: CGPoint) -> CGRect {
        CGRect(origin: CGPoint(x: origin.x + CGFloat(columns.lowerBound) * metrics.width, y: origin.y), size: metrics.size(columns.count))
    }

    private mutating func addLetters(_ run: Run, of line: Line, at origin: CGPoint) {
        let (ink, face) = (run.look.ink, typeface.face(run.pen.traits))
        let batch = batch(of: Lettering(ink: ink, font: face))
        let baseline = origin.y + metrics.baseline
        for column in run.columns {
            let x = origin.x + CGFloat(column) * metrics.width
            switch line.cells[column].content {
            case .blank, .rest, .letter(" "): continue
            case .letter(let letter) where letter.isASCII: letters[batch].add(typeface.glyph(letter, face), x: x, baseline: baseline)
            case .letter, .cluster:
                guard let letter = line.picture(at: column) else { continue }
                let columns = line.isMiddle(column + 1) ? 2 : 1
                switch typeface.figure(letter, columns: columns, face: face) {
                case .glyph(let glyph, let font, let indent):
                    let batch = font == face ? batch : self.batch(of: Lettering(ink: ink, font: font))
                    letters[batch].add(glyph, x: x + indent, baseline: baseline)
                    if typeface.isColored(font) { slowOnes += 4 }
                case .line(let line, let scale, let indent):
                    words.append((line, ink, scale, CGPoint(x: x + indent, y: baseline)))
                    slowOnes += 1
                case .shape(let shape): add(shape, at: CGPoint(x: x, y: origin.y), columns, run.look)
                }
            }
        }
    }

    private mutating func batch(of lettering: Lettering) -> Int {
        if let batch = batches[lettering] { return batch }
        batches[lettering] = letters.count
        letters.append(Letters(lettering: lettering))
        return letters.count - 1
    }

    private mutating func add(_ shape: Shape, at corner: CGPoint, _ columns: Int, _ look: Look) {
        switch shape {
        case .rectangles(let rectangles): fills[look.ink, default: []] += rectangles.map { $0.offsetBy(dx: corner.x, dy: corner.y) }
        case .shade(let share): fills[look.ground.mixed(with: look.ink, share), default: []].append(CGRect(origin: corner, size: metrics.size(columns)))
        case .path(let path):
            var move = CGAffineTransform(translationX: corner.x, y: corner.y)
            if let moved = path.copy(using: &move) { curves[look.ink, default: []].append(moved) }
        }
    }
}

// Lines under or through the letters, and the cursor.
extension GridPainter {
    private mutating func addStrokes(_ run: Run, at origin: CGPoint) {
        let cell = cell(run.columns, origin)
        let (ink, stroke, pixel) = (run.look.ink, metrics.stroke, metrics.pixel)
        func line(_ top: CGFloat) -> CGRect { CGRect(x: cell.minX, y: cell.minY + top, width: cell.width, height: stroke) }
        let under = min(metrics.baseline + stroke + pixel, metrics.height - stroke)

        if run.pen.traits.contains(.struck) { fills[ink, default: []].append(line((metrics.baseline * 0.7 / pixel).rounded() * pixel)) }
        switch run.pen.underline {
        case .none: break
        case .single: fills[ink, default: []].append(line(under))
        case .double: fills[ink, default: []] += [line(metrics.height - 3 * stroke), line(metrics.height - stroke)]
        case .dotted: fills[ink, default: []] += stride(from: cell.minX, to: cell.maxX, by: 2 * stroke).map { CGRect(x: $0, y: cell.minY + under, width: stroke, height: stroke) }
        case .dashed: fills[ink, default: []] += run.columns.map { self.cell($0..<$0 + 1, origin) }.map { CGRect(x: $0.minX, y: $0.minY + under, width: ($0.width * 0.6 / pixel).rounded() * pixel, height: stroke) }
        case .curly: curves[ink, default: []].append(wave(cell, stroke))
        }
    }

    /// One wave for each letter, so that it goes on from one run to the next.
    private func wave(_ cell: CGRect, _ stroke: CGFloat) -> CGPath {
        let wave = CGMutablePath()
        let middle = cell.maxY - 1.5 * stroke
        wave.move(to: CGPoint(x: cell.minX, y: middle))
        for x in Swift.stride(from: cell.minX, to: cell.maxX, by: metrics.width) {
            for (half, height) in [(0.0, -2 * stroke), (0.5, 2 * stroke)] {
                let start = x + half * metrics.width
                wave.addQuadCurve(to: CGPoint(x: start + metrics.width / 2, y: middle), control: CGPoint(x: start + metrics.width / 4, y: middle + height))
            }
        }
        return wave.copy(strokingWithWidth: stroke, lineCap: .butt, lineJoin: .round, miterLimit: 1)
    }

    private mutating func add(_ cursor: CursorMark, at origin: CGPoint) {
        let cell = cell(cursor.columns, origin)
        let (stroke, thickness) = (metrics.stroke, 2 * metrics.stroke)
        if cursor.isHollow {
            marks += [
                CGRect(x: cell.minX, y: cell.minY, width: cell.width, height: stroke), CGRect(x: cell.minX, y: cell.maxY - stroke, width: cell.width, height: stroke),
                CGRect(x: cell.minX, y: cell.minY + stroke, width: stroke, height: cell.height - 2 * stroke),
                CGRect(x: cell.maxX - stroke, y: cell.minY + stroke, width: stroke, height: cell.height - 2 * stroke),
            ]
        } else if cursor.shape == .underline {
            marks.append(CGRect(x: cell.minX, y: cell.maxY - thickness, width: cell.width, height: thickness))
        } else if cursor.shape == .bar {
            marks.append(CGRect(x: cell.minX, y: cell.minY, width: thickness, height: cell.height))
        }
    }

    /// What is being composed, over the letters it does not belong to yet. To be called once they are painted.
    func paint(_ composition: Composition, at origin: CGPoint) {
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: composition.text, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): typeface.font(0), NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
        ]))
        let width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        let ink = isReversed ? colors.background : colors.text
        fill([CGRect(x: origin.x, y: origin.y, width: width + metrics.width, height: metrics.height)], background)
        fill([CGRect(x: origin.x + width, y: origin.y, width: 2 * metrics.stroke, height: metrics.height)], colors.cursor)
        fill([CGRect(x: origin.x, y: origin.y + metrics.height - metrics.stroke, width: width, height: metrics.stroke)], ink)
        context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        context.textPosition = CGPoint(x: origin.x, y: origin.y + metrics.baseline)
        CTLineDraw(line, context)
    }
}
