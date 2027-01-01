/// What the person marked with the mouse.
struct Selection: Equatable {
    enum Grain: Equatable {
        case letters, words, lines
    }

    let grain: Grain
    /// What the first click took: it stays marked, whichever way the mouse goes.
    private let origin: Range<Place>
    private(set) var range: Range<Place>

    init(from place: Place, by grain: Grain, in screen: Screen) {
        self.grain = grain
        origin = grain.range(around: place, in: screen)
        range = origin
    }

    init(_ range: Range<Place>) { (grain, origin, self.range) = (.letters, range, range) }

    init(everythingIn screen: Screen) {
        let last = screen.numbers.last { screen[$0].used > 0 } ?? screen.numbers.lowerBound
        grain = .letters
        origin = Place(line: screen.numbers.lowerBound, column: 0)..<Place(line: last, column: screen.size.columns)
        range = origin
    }

    var isEmpty: Bool { range.isEmpty }

    mutating func extend(to place: Place, in screen: Screen) {
        let reached = grain.range(around: place, in: screen)
        range = min(origin.lowerBound, reached.lowerBound)..<max(origin.upperBound, reached.upperBound)
    }

    /// Which part of a line it covers, if any.
    func columns(ofLine line: Int, width: Int) -> Range<Int>? {
        guard !isEmpty, range.lowerBound.line...range.upperBound.line ~= line else { return nil }
        let start = line == range.lowerBound.line ? range.lowerBound.column : 0
        let end = line == range.upperBound.line ? range.upperBound.column : width
        return start < min(end, width) ? start..<min(end, width) : nil
    }
}

extension Selection.Grain {
    fileprivate func range(around place: Place, in screen: Screen) -> Range<Place> {
        switch self {
        case .letters: screen.start(of: place)..<screen.start(of: place)
        case .words: screen.word(at: place)
        case .lines: screen.paragraph(at: place)
        }
    }
}

extension Screen {
    /// As the program wrote it: what the edge cut is joined, and the empty end of a line is left out.
    func text(in range: Range<Place>) -> String {
        guard !range.isEmpty else { return "" }
        let lines = max(range.lowerBound.line, numbers.lowerBound)..<min(range.upperBound.line + 1, numbers.upperBound)
        var text = ""
        for number in lines {
            let line = self[number]
            let start = number == range.lowerBound.line ? range.lowerBound.column : 0
            let end = number == range.upperBound.line ? range.upperBound.column : Int.max
            var piece = line.text(in: min(start, line.used)..<max(min(start, line.used), min(end, line.used)))
            if end > line.used, !line.wraps {
                while piece.last == " " { piece.removeLast() }
            }
            text += piece
            if number < lines.upperBound - 1, !line.wraps { text += "\n" }
        }
        return text
    }
}
