/// When a job comes round, the way people say it: some days of the week or of the month, at one time of the day.
///
/// Proxmox can be told more intricate things. They have no rhythm.
public struct Rhythm: Hashable, Sendable {
    public private(set) var days: Days
    public var time: Time

    /// One at least.
    public enum Days: Hashable, Sendable {
        case week(Set<Weekday>)
        /// From 1 to 31. A month that has no such day goes by.
        case month(Set<Int>)
    }

    public struct Time: Hashable, Sendable {
        public let hour: Int
        public let minute: Int

        public init?(hour: Int, minute: Int) {
            guard (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
            (self.hour, self.minute) = (hour, minute)
        }

        /// Goes round the clock.
        public func adding(minutes: Int) -> Time {
            let total = ((hour * 60 + minute + minutes) % 1440 + 1440) % 1440
            return Time(hour: total / 60, minute: total % 60) ?? self
        }

        /// `02:30`
        public var text: String { "\(hour < 10 ? "0" : "")\(hour):\(minute < 10 ? "0" : "")\(minute)" }
    }

    public static func everyDay(at time: Time) -> Rhythm { Rhythm(days: .week(Set(Weekday.allCases)), time: time) }
    public static func firstOfTheMonth(at time: Time) -> Rhythm { Rhythm(days: .month([1]), time: time) }

    /// Adds a day, or takes it away unless it is the last one.
    public mutating func toggle(_ day: Weekday) {
        guard case .week(let days) = days else { return }
        self.days = .week(days.toggling(day))
    }

    public mutating func toggle(dayOfTheMonth day: Int) {
        guard case .month(let days) = days, (1...31).contains(day) else { return }
        self.days = .month(days.toggling(day))
    }
}

extension Set {
    fileprivate func toggling(_ element: Element) -> Set {
        contains(element) ? (count > 1 ? subtracting([element]) : self) : union([element])
    }
}

extension Rhythm {
    /// `nil` for what cannot be said that way, and for what Proxmox would not understand.
    public init?(_ schedule: String) {
        guard let event = CalendarEvent(schedule), !event.isUniversal, event.years == .any, event.months == .any, event.seconds == .these([0]),
              case .these(let hours) = event.hours, case .these(let minutes) = event.minutes, hours.count == 1, minutes.count == 1,
              let time = Time(hour: hours[0], minute: minutes[0]) else { return nil }
        self.time = time
        switch event.days {
        case .any: days = .week(event.weekdays.isEmpty ? Set(Weekday.allCases) : event.weekdays)
        case .these(let numbers):
            // The 13th when it is a Friday: not something one picks on a calendar.
            guard event.weekdays.isEmpty, !numbers.isEmpty, numbers.allSatisfy({ (1...31).contains($0) }) else { return nil }
            days = .month(Set(numbers))
        }
    }

    /// As Proxmox writes it: `mon..fri 02:30`
    public var schedule: String {
        switch days {
        case .week(let days) where days.count == 7: time.text
        case .week(let days): "\(Self.spelled(days.map(\.rawValue)) { Weekday(rawValue: $0)?.spelling ?? "" }) \(time.text)"
        case .month(let days): "*-*-\(Self.spelled(Array(days)) { String($0) }) \(time.text)"
        }
    }

    /// Three in a row or more are written as a range.
    private static func spelled(_ numbers: [Int], _ name: (Int) -> String) -> String {
        var runs: [ClosedRange<Int>] = []
        for number in numbers.sorted() {
            if let last = runs.last, last.upperBound + 1 == number { runs[runs.count - 1] = last.lowerBound...number } else { runs.append(number...number) }
        }
        return runs.map { $0.count > 2 ? "\(name($0.lowerBound))..\(name($0.upperBound))" : $0.map(name).joined(separator: ",") }.joined(separator: ",")
    }
}
