import Foundation

/// Looks for a text, and for the addresses in it.
extension Screen {
    /// The nearest place where a text is written, above or below another one. Goes round once. Capitals and accents do not count.
    func nearest(_ wanted: String, to place: Range<Place>?, goingDown: Bool) -> Range<Place>? {
        guard !wanted.isEmpty, let last = numbers.last else { return nil }
        let origin = place ?? Place(line: last, column: size.columns)..<Place(line: last, column: size.columns)
        let start = paragraph(at: goingDown ? origin.upperBound : origin.lowerBound)
        // The other side of the one that is marked comes last, once everything else has been seen.
        if let found = find(wanted, in: start, goingDown: goingDown, where: { goingDown ? $0.lowerBound >= origin.upperBound : $0.upperBound <= origin.lowerBound }) { return found }
        var paragraph = start
        repeat {
            let next = goingDown ? paragraph.upperBound.line + 1 : paragraph.lowerBound.line - 1
            paragraph = self.paragraph(at: Place(line: numbers.contains(next) ? next : goingDown ? numbers.lowerBound : last, column: 0))
            if let found = find(wanted, in: paragraph, goingDown: goingDown, where: { _ in true }) { return found }
        } while paragraph != start
        return nil
    }

    private func find(_ wanted: String, in paragraph: Range<Place>, goingDown: Bool, where isRight: (Range<Place>) -> Bool) -> Range<Place>? {
        let text = text(in: paragraph)
        var rest = text.startIndex..<text.endIndex
        while let found = text.range(of: wanted, options: goingDown ? [.caseInsensitive, .diacriticInsensitive] : [.caseInsensitive, .diacriticInsensitive, .backwards], range: rest) {
            let places = self.place(after: text[..<found.lowerBound].utf16.count, in: paragraph)..<self.place(after: text[..<found.upperBound].utf16.count, in: paragraph)
            if isRight(places) { return places }
            rest = goingDown ? text.index(after: found.lowerBound)..<text.endIndex : text.startIndex..<text.index(before: found.upperBound)
        }
        return nil
    }

    /// Where one is in a paragraph after so many characters of its text.
    private func place(after length: Int, in paragraph: Range<Place>) -> Place {
        var left = length
        for number in paragraph.lowerBound.line...paragraph.upperBound.line {
            let line = self[number]
            for column in 0..<line.used where !line.isMiddle(column) {
                if left <= 0 { return Place(line: number, column: column) }
                left -= line.text(in: column..<column + 1).utf16.count
            }
            if left <= 0 { return Place(line: number, column: line.used) }
        }
        return paragraph.upperBound
    }

    /// The web address written there, even when the edge of the screen has cut it.
    func link(at place: Place) -> URL? {
        let paragraph = paragraph(at: place), text = text(in: paragraph)
        let index = self.text(in: paragraph.lowerBound..<place).utf16.count
        let links = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue).matches(in: text, range: NSRange(text.startIndex..., in: text))
        // What a machine writes is not to be trusted with more than a page.
        return links?.first { NSLocationInRange(index, $0.range) }?.url.flatMap { ["http", "https"].contains($0.scheme?.lowercased()) ? $0 : nil }
    }
}
