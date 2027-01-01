/// Reads a calendar event from left to right. What is not there is not taken, and leaves the text as it was.
struct EventReader {
    typealias Values = CalendarEvent.Values
    typealias DateParts = (years: Values, months: Values, days: Values)
    typealias TimeParts = (hours: Values, minutes: Values, seconds: Values)

    private var rest: Substring

    init(_ text: String) { rest = text[...] }

    var isAtEnd: Bool { rest.isEmpty }

    mutating func skipBlanks() { rest = rest.drop { $0 == " " || $0 == "\t" } }

    /// `mon..wed,sat`, `fri..mon`. Whole names and capitals are understood too.
    mutating func weekdays() -> Set<Weekday>? {
        list { reader -> Set<Weekday>? in
            guard let first = reader.weekday() else { return nil }
            guard reader.take("..") else { return [first] }
            guard let last = reader.weekday() else { return nil }
            let length = (last.rawValue - first.rawValue + 7) % 7
            return Set((0...length).compactMap { Weekday(rawValue: (first.rawValue - 1 + $0) % 7 + 1) })
        }
    }

    /// `*-*-1`, `2026-12-31`, or a month and a day alone: `12-31`.
    mutating func date() -> DateParts? {
        attempt { reader -> DateParts? in
            guard let years = reader.values(from: 0, below: 2200), reader.take("-"), let months = reader.values(from: 1, below: 13), reader.take("-"),
                  let days = reader.values(from: 1, below: 32) else { return nil }
            return (years, months, days)
        } ?? attempt { reader -> DateParts? in
            guard let months = reader.values(from: 1, below: 13), reader.take("-"), let days = reader.values(from: 1, below: 32) else { return nil }
            return (.any, months, days)
        }
    }

    /// `02:30`, `*/4:00:30`, or minutes alone: `15`.
    mutating func time() -> TimeParts? {
        attempt { reader -> TimeParts? in
            let hours = reader.attempt { reader -> Values? in
                guard let hours = reader.values(from: 0, below: 24), reader.take(":") else { return nil }
                return hours
            }
            guard let minutes = reader.values(from: 0, below: 60) else { return nil }
            let seconds = reader.attempt { reader -> Values? in reader.take(":") ? reader.values(from: 0, below: 60) : nil }
            return (hours ?? .any, minutes, seconds ?? .these([0]))
        }
    }

    /// `*`, `*/5`, `1,15`, `8..18/2`, `5/2`
    private mutating func values(from first: Int, below limit: Int) -> Values? {
        if take("*") {
            guard take("/") else { return .any }
            guard let step = number(below: limit), step > 0 else { return nil }
            return .these(Array(stride(from: first, to: limit, by: step)))
        }
        return list { $0.span(below: limit) }.map { .these($0.sorted()) }
    }

    private mutating func span(below limit: Int) -> Set<Int>? {
        guard let start = number(below: limit) else { return nil }
        var end: Int?
        if take("..") {
            guard let last = number(below: limit), last >= start else { return nil }
            end = last
        }
        guard take("/") else { return Set(start...(end ?? start)) }
        guard let step = number(below: limit) else { return nil }
        return step == 0 ? [start] : Set(stride(from: start, through: end ?? limit - 1, by: step))
    }

    private mutating func weekday() -> Weekday? {
        let word = rest.prefix { $0.isASCII && $0.isLetter }
        guard let day = Self.names[word.lowercased()] else { return nil }
        rest = rest.dropFirst(word.count)
        return day
    }

    private static let names: [String: Weekday] = {
        let whole = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"]
        return Dictionary(uniqueKeysWithValues: zip(whole, Weekday.allCases).flatMap { [($0, $1), ($1.spelling, $1)] })
    }()

    private mutating func number(below limit: Int) -> Int? {
        let digits = rest.prefix { ("0"..."9").contains($0) }
        guard let number = Int(digits), number < limit else { return nil }
        rest = rest.dropFirst(digits.count)
        return number
    }

    private mutating func take(_ text: String) -> Bool {
        guard rest.hasPrefix(text) else { return false }
        rest = rest.dropFirst(text.count)
        return true
    }

    /// One or several, separated by commas.
    private mutating func list<Element>(_ read: (inout EventReader) -> Set<Element>?) -> Set<Element>? {
        guard var found = attempt(read) else { return nil }
        while let more = attempt({ reader -> Set<Element>? in reader.take(",") ? read(&reader) : nil }) { found.formUnion(more) }
        return found
    }

    private mutating func attempt<Found>(_ read: (inout EventReader) -> Found?) -> Found? {
        var reader = self
        guard let found = read(&reader) else { return nil }
        self = reader
        return found
    }
}
