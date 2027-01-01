// What a program wipes. The ground it is writing on stays (`bce` in terminfo).
extension Screen {
    /// `CSI J`
    mutating func eraseScreen(_ part: Int) {
        let row = page.cursor.row
        switch part {
        case 0:
            eraseLine(0)
            for row in row + 1..<size.rows { eraseRow(row) }
        case 1:
            for row in 0..<row { eraseRow(row) }
            eraseLine(1)
        case 2:
            for row in 0..<size.rows { eraseRow(row) }
        case 3:
            history.removeAll()
        default: break
        }
    }

    /// `CSI K`. On a full line there is nothing left to erase after the cursor: its last letter stays.
    mutating func eraseLine(_ part: Int) {
        switch part {
        case 0: erase(page.cursor.column..<size.columns)
        case 1: erase(0..<visibleColumn + 1)
        case 2: erase(0..<size.columns)
        default: break
        }
    }

    /// `CSI X`
    mutating func eraseLetters(_ count: Int) { erase(visibleColumn..<min(visibleColumn + count, size.columns)) }

    /// `CSI @`
    mutating func insertBlanks(_ count: Int) {
        let (column, ground) = (visibleColumn, pen.ground)
        edit(page.cursor.row) { $0.insert(count, at: column, on: ground) }
    }

    /// `CSI P`
    mutating func removeLetters(_ count: Int) {
        let (column, ground) = (visibleColumn, pen.ground)
        edit(page.cursor.row) { $0.remove(count, at: column, on: ground) }
    }

    /// `ESC # 8`: a screen full of E, to adjust the tube.
    mutating func fillWithE() {
        page.margins = 0..<size.rows
        page.cursor = Cursor()
        let count = size.columns
        for row in 0..<size.rows {
            edit(row) { line in
                for column in 0..<count { line.write("E", columns: 1, at: column, Pen()) }
            }
        }
    }

    private mutating func erase(_ columns: Range<Int>) {
        let ground = pen.ground
        edit(page.cursor.row) { $0.erase(columns, on: ground) }
    }

    private mutating func eraseRow(_ row: Int) {
        let (columns, ground) = (0..<size.columns, pen.ground)
        edit(row) { $0.erase(columns, on: ground) }
    }
}
