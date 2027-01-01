extension Page {
    /// For the page of a program, that will draw it all again: its lines are only cut or made longer.
    mutating func crop(to size: GridSize) {
        let surplus = cursor.row - (size.rows - 1)
        if surplus > 0 {
            lines.removeFirst(surplus)
            cursor.row -= surplus
        }
        show(lines[...], size)
        cursor.column = min(cursor.column, size.columns - 1)
    }

    /// For the usual page: what the edge had cut is joined and cut again, and rows go to the history or come back from it.
    mutating func reflow(to size: GridSize, history: inout History) {
        let last = max(cursor.row, lines.lastIndex { $0.used > 0 } ?? 0)
        let isFull = last == lines.count - 1
        var flow = Reflow(lines: Array(history.all + lines[...last]), top: history.count, cursor: history.count + cursor.row)
        if lines[0].cells.count != size.columns { flow.wrap(at: size.columns) }

        // A page with room at its end keeps its first line. A full one keeps its last.
        var top = max(isFull ? 0 : flow.top, flow.lines.count - size.rows)
        // Whatever has to go, the cursor stays.
        top = min(max(top, flow.cursor - size.rows + 1), flow.cursor)

        history.replaceAll(with: flow.lines[..<top].lazy.map { $0.trimmed() })
        show(flow.lines[top...], size)
        cursor.row = flow.cursor - top
        if cursor.column >= size.columns { cursor.column = size.columns - 1 }
    }

    private mutating func show(_ new: ArraySlice<Line>, _ size: GridSize) {
        lines = new.prefix(size.rows).map { $0.fitted(to: size.columns) }
        while lines.count < size.rows { lines.append(Line(blank: size.columns)) }
        margins = 0..<size.rows
    }
}

/// All the lines of a terminal, the history first, while its width changes.
private struct Reflow {
    var lines: [Line]
    /// The first row of the screen, and the row of the cursor.
    var top: Int
    var cursor: Int

    mutating func wrap(at columns: Int) {
        let old = self
        lines = []
        lines.reserveCapacity(old.lines.count)
        var start = 0
        while start < old.lines.count {
            var end = start + 1
            while end < old.lines.count, old.lines[end - 1].wraps { end += 1 }
            let paragraph = start..<end
            let first = lines.count
            var movedTop = first + old.top - start
            if paragraph.contains(old.cursor) {
                // The line being typed stays as it is: the shell writes it again at the new width, and counts on finding it where it left it.
                lines += old.lines[paragraph]
                cursor = first + old.cursor - start
            } else if paragraph.count == 1, old.lines[start].used <= columns {
                lines.append(old.lines[start])
            } else {
                lines += Self.cut(old.lines[paragraph], at: columns)
                let before = old.lines[start..<max(start, min(old.top, end))].reduce(0) { $0 + $1.used }
                movedTop = min(first + before / columns, lines.count - 1)
            }
            if paragraph.contains(old.top) { top = movedTop }
            start = end
        }
    }

    private static func cut(_ paragraph: ArraySlice<Line>, at columns: Int) -> [Line] {
        var pieces = [Line()]
        for line in paragraph {
            let used = line.used
            var from = 0
            while from < used {
                var to = min(from + columns - pieces[pieces.count - 1].cells.count, used)
                // A wide letter goes whole to the next line.
                if to > from, to < used, case .rest = line.cells[to].content { to -= 1 }
                if to > from {
                    pieces[pieces.count - 1].append(from..<to, of: line)
                    from = to
                } else {
                    pieces[pieces.count - 1].wraps = true
                    pieces.append(Line())
                }
            }
        }
        pieces[pieces.count - 1].wraps = paragraph.last?.wraps ?? false
        return pieces
    }
}
