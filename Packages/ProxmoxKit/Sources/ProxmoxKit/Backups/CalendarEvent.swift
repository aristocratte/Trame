import Foundation

/// When something comes round, as Proxmox writes it: `mon..fri 02:30`, `*-*-1 03:00`, `daily`. It is a part of what systemd understands.
///
/// It is told in the time of the server, unless it ends with `UTC`.
public struct CalendarEvent: Hashable, Sendable {
    /// None for every day.
    let weekdays: Set<Weekday>
    let years, months, days: Values
    let hours, minutes, seconds: Values
    let isUniversal: Bool

    /// What one part of a date may be.
    enum Values: Hashable, Sendable {
        case any
        /// Sorted.
        case these([Int])

        func contains(_ value: Int) -> Bool {
            switch self {
            case .any: true
            case .these(let values): values.contains(value)
            }
        }

        func first(from value: Int, below limit: Int) -> Int? {
            switch self {
            case .any: value < limit ? value : nil
            case .these(let values): values.first { $0 >= value && $0 < limit }
            }
        }
    }

    /// `nil` when Proxmox would not understand it.
    public init?(_ text: String) {
        var words = text[...]
        isUniversal = words.hasSuffix("UTC")
        if isUniversal {
            words = words.dropLast(3)
            while words.last == " " { words.removeLast() }
        }
        var reader = EventReader(Self.shorthands[String(words)] ?? String(words))
        let weekdays = reader.weekdays()
        if weekdays != nil { reader.skipBlanks() }
        let date = reader.date()
        if date != nil { reader.skipBlanks() }
        let time = reader.time()
        guard reader.isAtEnd, weekdays != nil || date != nil || time != nil else { return nil }
        self.weekdays = weekdays ?? []
        (years, months, days) = date ?? (.any, .any, .any)
        (hours, minutes, seconds) = time ?? (.these([0]), .these([0]), .these([0]))
    }

    private static let shorthands = [
        "minutely": "*:*", "hourly": "*:00", "daily": "00:00", "weekly": "mon", "monthly": "*-*-1", "quarterly": "*-1,4,7,10-1",
        "semiannually": "*-1,7-1", "semi-annually": "*-1,7-1", "yearly": "*-1-1", "annually": "*-1-1",
    ]
}

extension CalendarEvent {
    /// The first time it comes round after a date. `nil` for one that never does, like 30 February.
    public func next(after date: Date, in timeZone: TimeZone) -> Date? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = isUniversal ? .gmt : timeZone

        let start = Date(timeIntervalSince1970: date.timeIntervalSince1970.rounded(.down) + 1)
        let clock = calendar.dateComponents([.hour, .minute, .second], from: start)
        var time = Clock(hour: clock.hour ?? 0, minute: clock.minute ?? 0, second: clock.second ?? 0)
        var day = calendar.startOfDay(for: start)
        // As far as Proxmox looks.
        for _ in 0..<1000 {
            let parts = calendar.dateComponents([.year, .month, .day, .weekday], from: day)
            guard let year = parts.year, let month = parts.month, let number = parts.day, let weekday = parts.weekday.flatMap(Weekday.init(gregorian:)) else { return nil }

            var following = calendar.date(byAdding: .day, value: 1, to: day)
            if !years.contains(year) {
                guard let next = years.first(from: year + 1, below: 2200) else { return nil }
                following = calendar.date(from: DateComponents(year: next, month: 1, day: 1))
            } else if !months.contains(month) {
                following = calendar.date(from: DateComponents(year: year, month: month + 1, day: 1))
            } else if days.contains(number), weekdays.isEmpty || weekdays.contains(weekday) {
                while let found = first(from: time) {
                    let next = calendar.date(from: DateComponents(year: year, month: month, day: number, hour: found.hour, minute: found.minute, second: found.second))
                    // An hour that the change of time leaves out does not come round that day.
                    if let next, next > date, calendar.component(.hour, from: next) == found.hour { return next }
                    time = found.following
                }
            }
            guard let following else { return nil }
            (day, time) = (following, Clock(hour: 0, minute: 0, second: 0))
        }
        return nil
    }

    /// The times it comes round between two dates, `limit` of them at most.
    public func dates(from start: Date, to end: Date, in timeZone: TimeZone, limit: Int) -> [Date] {
        var dates: [Date] = []
        while dates.count < limit, let next = next(after: dates.last ?? start, in: timeZone), next <= end { dates.append(next) }
        return dates
    }

    private struct Clock {
        let hour: Int
        let minute: Int
        let second: Int

        /// A second later. The hour may be 24: nothing is left of the day then.
        var following: Clock {
            second < 59 ? Clock(hour: hour, minute: minute, second: second + 1)
                : minute < 59 ? Clock(hour: hour, minute: minute + 1, second: 0) : Clock(hour: hour + 1, minute: 0, second: 0)
        }
    }

    /// The first of its times in a day, from one on.
    private func first(from clock: Clock) -> Clock? {
        guard let hour = hours.first(from: clock.hour, below: 24) else { return nil }
        guard hour == clock.hour else { return first(in: hour, from: 0, 0) }
        return first(in: hour, from: clock.minute, clock.second) ?? hours.first(from: hour + 1, below: 24).flatMap { first(in: $0, from: 0, 0) }
    }

    private func first(in hour: Int, from minute: Int, _ second: Int) -> Clock? {
        guard let found = minutes.first(from: minute, below: 60) else { return nil }
        if let second = seconds.first(from: found == minute ? second : 0, below: 60) { return Clock(hour: hour, minute: found, second: second) }
        return first(in: hour, from: found + 1, 0)
    }
}

public enum Weekday: Int, CaseIterable, Hashable, Sendable {
    case monday = 1, tuesday, wednesday, thursday, friday, saturday, sunday

    /// The calendar of the Mac starts its weeks on Sunday.
    public init?(gregorian number: Int) { self.init(rawValue: (number + 5) % 7 + 1) }

    /// `mon`
    var spelling: String { ["mon", "tue", "wed", "thu", "fri", "sat", "sun"][rawValue - 1] }
}
