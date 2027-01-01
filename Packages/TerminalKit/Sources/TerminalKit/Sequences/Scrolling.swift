// Lines that move up and down.
extension Screen {
    /// One row down. At the end of the rows that scroll, they do.
    mutating func index() {
        if page.cursor.row == page.margins.upperBound - 1 {
            scrollUp(1, in: page.margins, keepsHistory: true)
        } else if page.cursor.row < size.rows - 1 {
            page.cursor.row += 1
        }
    }

    /// One row up.
    mutating func reverseIndex() {
        if page.cursor.row == page.margins.lowerBound {
            scrollDown(1, in: page.margins)
        } else if page.cursor.row > 0 {
            page.cursor.row -= 1
        }
    }

    /// - Parameter keepsHistory: whether what leaves by the top of the screen can be read again.
    mutating func scrollUp(_ count: Int, in rows: Range<Int>, keepsHistory: Bool) {
        let isKept = keepsHistory && rows.lowerBound == 0 && !isOnOtherPage
        for _ in 0..<min(count, rows.count) {
            var line = page.lines.remove(at: rows.lowerBound)
            if isKept { history.append(line.trimmed()) }
            renew(&line)
            page.lines.insert(line, at: rows.upperBound - 1)
        }
        // A line that went to the history took its number with it, and so did the others.
        if !isKept { stamp(rows) }
        if rows.lowerBound > 0 { page.lines[rows.lowerBound - 1].wraps = false }
    }

    mutating func scrollDown(_ count: Int, in rows: Range<Int>) {
        for _ in 0..<min(count, rows.count) {
            var line = page.lines.remove(at: rows.upperBound - 1)
            renew(&line)
            page.lines.insert(line, at: rows.lowerBound)
        }
        stamp(rows)
        page.lines[rows.upperBound - 1].wraps = false
        if rows.lowerBound > 0 { page.lines[rows.lowerBound - 1].wraps = false }
    }

    /// `CSI L` and `CSI M`: only among the rows that scroll.
    mutating func insertLines(_ count: Int) {
        guard page.margins.contains(page.cursor.row) else { return }
        scrollDown(count, in: page.cursor.row..<page.margins.upperBound)
        page.cursor.column = 0
    }

    mutating func removeLines(_ count: Int) {
        guard page.margins.contains(page.cursor.row) else { return }
        scrollUp(count, in: page.cursor.row..<page.margins.upperBound, keepsHistory: false)
        page.cursor.column = 0
    }

    /// The line that left comes back blank: no need for another one.
    private func renew(_ line: inout Line) {
        line.erase(0..<size.columns, on: pen.ground)
        line.stamp = clock
    }

    private mutating func stamp(_ rows: Range<Int>) {
        for row in rows { page.lines[row].stamp = clock }
    }
}
