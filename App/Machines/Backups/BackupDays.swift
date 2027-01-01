import Foundation

/// The last days in a row, today at the end, and those that have a backup.
nonisolated struct BackupDays: Hashable {
    struct Month: Hashable {
        let day: Int
        /// `nov.`
        let title: String
    }

    let count: Int
    /// By their place in the row.
    let kept: Set<Int>
    /// Where each month starts, without one so close to today that its name would not fit.
    let months: [Month]

    init(count: Int, backups: [Date], today: Date = .now, calendar: Calendar = .current) {
        self.count = count
        let last = calendar.startOfDay(for: today)
        func place(of date: Date) -> Int? {
            guard let age = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: last).day, (0..<count).contains(age) else { return nil }
            return count - 1 - age
        }
        kept = Set(backups.compactMap(place))

        let name = Date.FormatStyle(locale: .french, calendar: calendar, timeZone: calendar.timeZone).month(.abbreviated)
        var months: [Month] = []
        var month = calendar.dateInterval(of: .month, for: last)?.start
        while let start = month, let day = place(of: start) {
            if count - day > 13 { months.insert(Month(day: day, title: start.formatted(name)), at: 0) }
            month = calendar.date(byAdding: .month, value: -1, to: start)
        }
        self.months = months
    }
}
