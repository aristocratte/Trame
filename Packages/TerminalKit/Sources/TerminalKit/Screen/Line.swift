/// A row of text: as wide as the screen while it is on it, cut after its last letter once it has scrolled away.
struct Line {
    private(set) var cells: [Cell]
    private(set) var clusters: [String] = []
    /// Every cell from this one on is bare. Most lines are short: the end of a line that was never written to is never read either.
    private var reach = 0
    /// The text goes on in the next line: the edge of the screen cut it, not the program.
    var wraps = false
    /// When it last changed. A view draws it again only then.
    var stamp = 0

    init(blank columns: Int = 0, on ground: Ink = .standard) {
        cells = Array(repeating: Cell(blankOn: ground), count: columns)
        if ground != .standard { reach = columns }
    }

    /// The columns up to the last one that shows something.
    var used: Int {
        cells.withUnsafeBufferPointer { cells in
            var end = reach
            while end > 0, cells[end - 1].isBare { end -= 1 }
            return end
        }
    }

    /// Plain letters, one column each: nearly everything a machine says.
    mutating func write(ascii letters: UnsafeBufferPointer<UInt8>, at column: Int, _ pen: Pen) {
        let count = letters.count
        precondition(column >= 0 && column + count <= cells.count)
        cut(at: column)
        cut(at: column + count)
        reach = max(reach, column + count)
        cells.withUnsafeMutableBufferPointer { cells in
            guard let first = cells.baseAddress, let letters = letters.baseAddress else { return }
            let places = first + column
            var cell = Cell(.blank, pen)
            var index = 0
            while index < count {
                cell.content = .letter(Unicode.Scalar(letters[index]))
                places[index] = cell
                index += 1
            }
        }
    }

    mutating func write(_ letter: Unicode.Scalar, columns: Int, at column: Int, _ pen: Pen) {
        cut(at: column)
        cut(at: column + columns)
        reach = max(reach, column + columns)
        cells[column] = Cell(.letter(letter), pen)
        if columns == 2 { cells[column + 1] = Cell(.rest, pen) }
    }

    mutating func erase(_ columns: Range<Int>, on ground: Ink) {
        let columns = columns.clamped(to: 0..<cells.count)
        guard !columns.isEmpty else { return }
        cut(at: columns.lowerBound)
        cut(at: columns.upperBound)
        if columns.upperBound == cells.count { wraps = false }
        if ground == .standard {
            fill(columns.clamped(to: 0..<reach), with: Cell())
            if columns.upperBound >= reach { reach = min(reach, columns.lowerBound) }
        } else {
            fill(columns, with: Cell(blankOn: ground))
            reach = max(reach, columns.upperBound)
        }
    }

    /// Makes room at a column. What reaches the edge is lost.
    mutating func insert(_ count: Int, at column: Int, on ground: Ink) {
        let count = min(count, cells.count - column)
        guard count > 0 else { return }
        cut(at: column)
        cut(at: cells.count - count)
        cells.withUnsafeMutableBufferPointer { cells in
            var place = cells.count - 1
            while place >= column + count {
                cells[place] = cells[place - count]
                place -= 1
            }
        }
        reach = min(max(reach, column) + count, cells.count)
        erase(column..<column + count, on: ground)
    }

    /// Takes letters out: the rest of the line moves left.
    mutating func remove(_ count: Int, at column: Int, on ground: Ink) {
        let count = min(count, cells.count - column)
        guard count > 0 else { return }
        cut(at: column)
        cut(at: column + count)
        cells.withUnsafeMutableBufferPointer { cells in
            var place = column
            while place < cells.count - count {
                cells[place] = cells[place + count]
                place += 1
            }
        }
        erase(cells.count - count..<cells.count, on: ground)
    }

    private mutating func fill(_ columns: Range<Int>, with cell: Cell) {
        cells.withUnsafeMutableBufferPointer { cells in
            var place = columns.lowerBound
            while place < columns.upperBound {
                cells[place] = cell
                place += 1
            }
        }
    }

    /// Half a wide letter means nothing: when one stands across this border, both halves go.
    private mutating func cut(at column: Int) {
        guard column > 0, column < cells.count, case .rest = cells[column].content else { return }
        cells[column - 1] = Cell(blankOn: cells[column - 1].pen.ground)
        cells[column] = Cell(blankOn: cells[column].pen.ground)
    }
}

// Letters made of several scalars.
extension Line {
    /// An emoji of a family with its skin tones holds eleven. A machine may send thousands.
    private static let mostScalars = 12

    /// Adds an accent to the letter that ends just before a column.
    mutating func combine(_ mark: Unicode.Scalar, before column: Int) {
        guard column > 0, column <= cells.count else { return }
        var place = column - 1
        if case .rest = cells[place].content { place -= 1 }
        reach = max(reach, column)
        switch cells[place].content {
        case .blank: cells[place].content = keep(" \(mark)")
        case .letter(let letter): cells[place].content = keep("\(letter)\(mark)")
        case .cluster(let index):
            if clusters[Int(index)].unicodeScalars.count < Self.mostScalars { clusters[Int(index)].unicodeScalars.append(mark) }
        case .rest: break
        }
    }

    /// The two letters of a country make its flag, as wide as they were. False when the letter before is not half a flag.
    mutating func completeFlag(with second: Unicode.Scalar, at column: Int) -> Bool {
        guard second.isRegionalIndicator, column > 0, column < cells.count,
              case .letter(let first) = cells[column - 1].content, first.isRegionalIndicator else { return false }
        cut(at: column + 1)
        reach = max(reach, column + 1)
        cells[column - 1].content = keep("\(first)\(second)")
        cells[column] = Cell(.rest, cells[column - 1].pen)
        return true
    }

    private mutating func keep(_ text: String) -> Cell.Content {
        if clusters.count >= 2 * cells.count { forgetUnusedClusters() }
        clusters.append(text)
        return .cluster(UInt16(clusters.count - 1))
    }

    private mutating func forgetUnusedClusters() {
        let all = clusters
        clusters = []
        for place in cells.indices {
            guard case .cluster(let index) = cells[place].content else { continue }
            clusters.append(all[Int(index)])
            cells[place].content = .cluster(UInt16(clusters.count - 1))
        }
    }
}

// What becomes of a line that leaves the screen, or of a screen that changes its width.
extension Line {
    /// Without the bare ground at its end.
    func trimmed() -> Line {
        let used = used
        return used == cells.count ? self : slice(0..<used)
    }

    func fitted(to columns: Int) -> Line {
        var line = self
        if cells.count > columns {
            line.cut(at: columns)
            line = line.slice(0..<columns)
        } else {
            line.cells += Array(repeating: Cell(), count: columns - cells.count)
        }
        return line
    }

    private func slice(_ columns: Range<Int>) -> Line {
        var line = self
        line.cells = Array(cells[columns])
        line.reach = min(reach, columns.count)
        if !clusters.isEmpty { line.forgetUnusedClusters() }
        return line
    }

    /// Adds letters of another line to the end of this one.
    mutating func append(_ columns: Range<Int>, of other: Line) {
        defer { reach = cells.count }
        guard !other.clusters.isEmpty else { return cells += other.cells[columns] }
        for cell in other.cells[columns] {
            cells.append(cell)
            if case .cluster(let index) = cell.content {
                clusters.append(other.clusters[Int(index)])
                cells[cells.count - 1].content = .cluster(UInt16(clusters.count - 1))
            }
        }
    }
}

// Reading it.
extension Line {
    /// The letter to draw at a column. Programs count two columns for each part of an emoji, the hand and its colour, but it is one picture:
    /// it goes to the first ones, and `nil` to the others.
    func picture(at column: Int) -> String? {
        guard !isPartOfEmoji(at: column) else { return nil }
        var picture = text(in: column..<column + 1)
        var next = column + 2
        while isPartOfEmoji(at: next) {
            picture += text(in: next..<next + 1)
            next += 2
        }
        return picture
    }

    /// Whether it says more about the emoji just before.
    private func isPartOfEmoji(at column: Int) -> Bool {
        guard column >= 2, isMiddle(column + 1), isMiddle(column - 1), let letter = text(in: column..<column + 1).unicodeScalars.first else { return false }
        let before = text(in: column - 2..<column - 1).unicodeScalars
        return before.last == "\u{200D}" || letter.properties.isEmojiModifier && before.last?.properties.isEmojiModifierBase == true
    }

    /// The right half of a wide letter.
    func isMiddle(_ column: Int) -> Bool {
        guard cells.indices.contains(column), case .rest = cells[column].content else { return false }
        return true
    }

    func text(in columns: Range<Int>) -> String {
        var text = ""
        for cell in cells[columns.clamped(to: 0..<cells.count)] {
            switch cell.content {
            case .blank: text.unicodeScalars.append(" ")
            case .letter(let letter): text.unicodeScalars.append(letter)
            case .cluster(let index): text += clusters[Int(index)]
            case .rest: break
            }
        }
        return text
    }
}
