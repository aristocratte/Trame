import AppKit

/// Where things are, and how they look.
extension TerminalSurface {
    /// How much of the text is above the view, in whole pixels.
    var offset: CGFloat { (scroller.offset / metrics.pixel).rounded() * metrics.pixel }

    func rectangle(ofLine number: Int) -> CGRect {
        CGRect(x: 0, y: outfit.margin + CGFloat(number - screen.numbers.lowerBound) * metrics.height - offset, width: bounds.width, height: metrics.height)
    }

    /// Where the next letter goes, for what has to stand next to it.
    var cursorRectangle: CGRect {
        let place = screen.cursorPlace
        return CGRect(origin: CGPoint(x: outfit.margin + CGFloat(place.column) * metrics.width, y: rectangle(ofLine: place.line).minY), size: metrics.size(1))
    }

    var visibleLines: Range<Int> {
        let start = offset - outfit.margin
        let first = Int(((start + emptyTop) / metrics.height).rounded(.down))
        let last = Int(((start + bounds.height) / metrics.height).rounded(.up))
        let numbers = screen.numbers
        return (numbers.lowerBound + first..<numbers.lowerBound + max(first, last)).clamped(to: numbers)
    }

    /// At the end of the text, the margin above the page stays empty. It gives way as soon as one scrolls up: lines then go to the edge.
    private var emptyTop: CGFloat { min(max(outfit.margin - (scroller.lastOffset - offset), 0), outfit.margin) }

    func markedColumns(ofLine number: Int) -> Range<Int>? { terminal.selection?.columns(ofLine: number, width: screen.size.columns) }

    /// `nil` while it is out, or hidden by the program.
    var cursorMark: CursorMark? {
        let screen = screen
        guard screen.modes.showsCursor, composition.isEmpty, !focus.isHere || !screen.modes.cursorBlinks || blink.isLit(at: now) else { return nil }
        let line = screen.page.lines[screen.page.cursor.row]
        let start = line.isMiddle(screen.visibleColumn) ? screen.visibleColumn - 1 : screen.visibleColumn
        return CursorMark(columns: start..<start + (line.isMiddle(start + 1) ? 2 : 1), shape: screen.modes.cursorShape, isHollow: !focus.isHere)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let (screen, cursor) = (screen, cursorMark)
        var painter = GridPainter(context: context, typeface: typeface, colors: outfit.colors, isReversed: screen.modes.reversesColors)
        context.setFillColor(typeface.ink(painter.background))
        context.fill(dirtyRect)
        context.clip(to: CGRect(x: 0, y: emptyTop, width: bounds.width, height: bounds.height))
        let isForDisplay = NSGraphicsContext.currentContextDrawingToScreen()
        var left: [CGRect] = []
        for number in visibleLines {
            let row = rectangle(ofLine: number)
            // An accent on a capital reaches into the line above.
            guard needsToDraw(row.insetBy(dx: 0, dy: -metrics.height / 4)) else { continue }
            guard !isForDisplay || !painter.isTired else {
                left.append(row)
                continue
            }
            painter.add(
                screen[number], columns: screen.size.columns, at: CGPoint(x: outfit.margin, y: row.minY),
                marked: markedColumns(ofLine: number), cursor: number == screen.cursorPlace.line ? cursor : nil
            )
        }
        painter.paint()
        if !composition.isEmpty, needsToDraw(cursorRectangle) { painter.paint(composition, at: cursorRectangle.origin) }
        if !left.isEmpty { Task { [weak self] in for row in left { self?.setNeedsDisplay(row) } } }
    }
}
