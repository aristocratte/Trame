// What a machine writes in plain text.
extension Screen {
    /// Letters that need no decoding, many at once.
    mutating func write(ascii run: UnsafeBufferPointer<UInt8>) {
        guard letters.isPlain, !modes.inserts else {
            for byte in run { write(Unicode.Scalar(byte)) }
            return
        }
        guard let last = run.last else { return }
        lastLetter = Unicode.Scalar(last)
        var start = 0
        while start < run.count {
            if page.cursor.column >= size.columns {
                if modes.wraps {
                    goOnBelow()
                } else {
                    // Every letter lands on the last column: only the last one is seen.
                    page.cursor.column = size.columns - 1
                    start = run.count - 1
                }
            }
            let count = min(size.columns - page.cursor.column, run.count - start)
            let piece = UnsafeBufferPointer(rebasing: run[start..<start + count])
            page.lines[page.cursor.row].stamp = clock
            page.lines[page.cursor.row].write(ascii: piece, at: page.cursor.column, pen)
            page.cursor.column += count
            start += count
        }
    }

    mutating func write(_ scalar: Unicode.Scalar) {
        let letter = letters.translate(scalar)
        let columns = letter.columns
        guard columns > 0 else { return combine(letter) }
        if letter.isRegionalIndicator, completeFlag(with: letter) { return }

        if page.cursor.column + columns > size.columns {
            if modes.wraps {
                // Room for half a wide letter stays empty.
                let room = page.cursor.column..<size.columns
                edit(page.cursor.row) { $0.erase(room, on: .standard) }
                goOnBelow()
            } else {
                page.cursor.column = size.columns - columns
            }
        }
        let (column, pen, inserts) = (page.cursor.column, pen, modes.inserts)
        edit(page.cursor.row) { line in
            if inserts { line.insert(columns, at: column, on: pen.ground) }
            line.write(letter, columns: columns, at: column, pen)
        }
        page.cursor.column += columns
        lastLetter = letter
    }

    /// `CSI b`: ncurses draws its long lines with it.
    mutating func repeatLastLetter(_ count: Int) {
        guard let lastLetter else { return }
        // It was translated when it was written.
        let sets = letters
        letters = CharacterSets()
        for _ in 0..<min(count, size.columns * size.rows) { write(lastLetter) }
        letters = sets
    }

    private mutating func combine(_ mark: Unicode.Scalar) {
        guard !mark.isInvisibleFormat else { return }
        let column = page.cursor.column
        edit(page.cursor.row) { $0.combine(mark, before: column) }
    }

    private mutating func completeFlag(with letter: Unicode.Scalar) -> Bool {
        let column = page.cursor.column
        var isComplete = false
        edit(page.cursor.row) { isComplete = $0.completeFlag(with: letter, at: column) }
        if isComplete { page.cursor.column += 1 }
        return isComplete
    }

    /// The edge of the screen ends the line, not the program: a copy joins the two again.
    private mutating func goOnBelow() {
        page.lines[page.cursor.row].wraps = true
        page.cursor.column = 0
        index()
    }
}
