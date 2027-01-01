// Where the next letter goes.
extension Screen {
    /// The column the cursor shows on: a full line keeps it on its last one.
    var visibleColumn: Int { min(page.cursor.column, size.columns - 1) }

    /// From the first row of the screen, or of the rows that scroll when the program counts from there.
    mutating func move(toRow row: Int, column: Int) {
        page.cursor.column = min(max(column, 0), size.columns - 1)
        if modes.usesOrigin {
            page.cursor.row = min(page.margins.lowerBound + max(row, 0), page.margins.upperBound - 1)
        } else {
            page.cursor.row = min(max(row, 0), size.rows - 1)
        }
    }

    mutating func move(toRow row: Int) { move(toRow: row, column: visibleColumn) }
    mutating func move(toColumn column: Int) { page.cursor.column = min(max(column, 0), size.columns - 1) }
    mutating func move(columns: Int) { move(toColumn: visibleColumn + columns) }

    /// Up or down, without leaving the rows that scroll when it starts among them.
    mutating func move(rows: Int) {
        let (row, margins) = (page.cursor.row, page.margins)
        let first = row >= margins.lowerBound ? margins.lowerBound : 0
        let last = row < margins.upperBound ? margins.upperBound - 1 : size.rows - 1
        page.cursor = Cursor(row: min(max(row + rows, first), last), column: visibleColumn)
    }

    /// `CSI r`: two rows at least, or the program asked for nothing that makes sense.
    mutating func setMargins(first: Int, last: Int) {
        let last = min(last, size.rows)
        guard first >= 1, first < last else { return }
        page.margins = first - 1..<last
        move(toRow: 0, column: 0)
    }

    mutating func tab(_ count: Int) {
        for _ in 0..<min(count, size.columns) where page.cursor.column < size.columns - 1 {
            page.cursor.column = tabs.next(after: page.cursor.column)
        }
    }

    mutating func tabBack(_ count: Int) {
        for _ in 0..<min(count, size.columns) { page.cursor.column = tabs.previous(before: visibleColumn) }
    }
}
