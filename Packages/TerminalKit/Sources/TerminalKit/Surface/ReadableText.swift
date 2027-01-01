import Foundation

/// The lines of a terminal as one text, for who listens to it: VoiceOver counts in letters of that text, never in columns.
struct ReadableText {
    let text: String
    /// Where each line starts, and where the text ends.
    private let starts: [Int]
    private let firstNumber: Int

    init(_ screen: Screen) {
        var (text, starts, length) = ("", [0], 0)
        let last = max(screen.cursorPlace.line, screen.numbers.last { screen[$0].used > 0 } ?? 0)
        for number in screen.numbers.lowerBound...last {
            let line = screen[number]
            let words = line.text(in: 0..<line.used) + "\n"
            text += words
            length += words.utf16.count
            starts.append(length)
        }
        (self.text, self.starts, firstNumber) = (text, starts, screen.numbers.lowerBound)
    }

    var length: Int { starts[starts.count - 1] }
    var lineCount: Int { starts.count - 1 }

    func string(in range: NSRange) -> String? {
        guard range.location >= 0, range.length >= 0, NSMaxRange(range) <= length else { return nil }
        return (text as NSString).substring(with: range)
    }

    /// The line that holds a letter, counted from the first one of the text.
    func line(at index: Int) -> Int {
        var (low, high) = (0, lineCount - 1)
        while low < high {
            let middle = (low + high + 1) / 2
            if starts[middle] <= index { low = middle } else { high = middle - 1 }
        }
        return low
    }

    func range(ofLine line: Int) -> NSRange {
        guard 0..<lineCount ~= line else { return NSRange(location: NSNotFound, length: 0) }
        return NSRange(location: starts[line], length: starts[line + 1] - starts[line])
    }

    /// Which letter stands at a place of the screen.
    func index(of place: Place, in screen: Screen) -> Int {
        let line = min(max(place.line - firstNumber, 0), lineCount - 1)
        let words = screen[firstNumber + line]
        return starts[line] + words.text(in: 0..<min(place.column, words.used)).utf16.count
    }

    /// And the other way round. A letter that is half of an emoji is where the emoji is.
    func place(of index: Int, in screen: Screen) -> Place {
        let line = line(at: min(max(index, 0), length))
        let words = screen[firstNumber + line]
        var (column, length) = (0, starts[line])
        while column < words.used {
            length += words.text(in: column..<column + 1).utf16.count
            if length > index { break }
            column += 1
        }
        return Place(line: firstNumber + line, column: column)
    }
}
