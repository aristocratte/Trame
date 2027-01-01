/// Between two letters: how many columns into which line. Lines are numbered from the first one the machine ever wrote.
struct Place: Comparable {
    var line: Int
    var column: Int

    static func < (one: Place, other: Place) -> Bool { (one.line, one.column) < (other.line, other.column) }
}

// What is around a place.
extension Screen {
    /// `/etc/pve/lxc/109.conf`, `root@pam` or `192.168.1.10:8006`. Empty where nothing is written, a single letter when it separates words.
    func word(at place: Place) -> Range<Place> {
        guard let kind = self[place.line].kind(at: place.column) else { return place..<place }
        var (first, last) = (place, place)
        if kind == .word {
            while let previous = neighbour(of: first, by: -1, from: place), self[previous.line].kind(at: previous.column) == .word { first = previous }
            while let next = neighbour(of: last, by: 1, from: place), self[next.line].kind(at: next.column) == .word { last = next }
            // `eth0:` is about eth0.
            while last > place, ".:?".contains(self[last.line].text(in: last.column..<last.column + 1)), let previous = neighbour(of: last, by: -1, from: place) {
                last = previous
            }
        }
        return start(of: first)..<start(of: Place(line: last.line, column: last.column + 1), step: 1)
    }

    /// A whole line as the program wrote it, even when the edge of the screen cut it in several.
    func paragraph(at place: Place) -> Range<Place> {
        var (first, last) = (place.line, place.line)
        while numbers.contains(first - 1), self[first - 1].wraps { first -= 1 }
        while numbers.contains(last + 1), self[last].wraps { last += 1 }
        return Place(line: first, column: 0)..<Place(line: last, column: size.columns)
    }

    /// The same place, or the nearest one that is not in the middle of a wide letter.
    func start(of place: Place, step: Int = -1) -> Place {
        Place(line: place.line, column: self[place.line].isMiddle(place.column) ? place.column + step : place.column)
    }

    /// The letter before or after, across the edge when it only cut the line. A word is not looked for further than fifty lines.
    private func neighbour(of place: Place, by step: Int, from origin: Place) -> Place? {
        let column = place.column + step
        if 0..<self[place.line].used ~= column { return Place(line: place.line, column: column) }
        let line = place.line + step
        guard numbers.contains(line), abs(line - origin.line) <= 50, self[min(line, place.line)].wraps else { return nil }
        return Place(line: line, column: step > 0 ? 0 : max(self[line].used - 1, 0))
    }
}

extension Line {
    fileprivate enum Kind {
        case word, separator
    }

    /// `nil` where nothing is written.
    fileprivate func kind(at column: Int) -> Kind? {
        let column = isMiddle(column) ? column - 1 : column
        guard let letter = text(in: column..<column + 1).unicodeScalars.first, !letter.properties.isWhitespace else { return nil }
        let isPart = letter.properties.isAlphabetic || letter.properties.numericType != nil || "-_./\\~@:%+=?&#".unicodeScalars.contains(letter)
        return isPart ? .word : .separator
    }
}
