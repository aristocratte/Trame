import Foundation
import ProxmoxKit

/// A part of a history: all of it when it is short, a month when it is not.
nonisolated struct TaskGroup: Hashable, Identifiable {
    /// The first moment of the month. `nil` when the history is short enough to go without signposts.
    let month: Date?
    let stretches: [TaskStretch]

    var id: Date { month ?? .distantPast }

    /// `Décembre`, `Décembre 2025` once the year is over.
    func title(in calendar: Calendar = .current) -> String? {
        month.map { month in
            let style = Date.FormatStyle(locale: .french, calendar: calendar, timeZone: calendar.timeZone).month(.wide)
            let name = month.formatted(calendar.isDate(month, equalTo: .now, toGranularity: .year) ? style : style.year())
            return name.prefix(1).uppercased() + name.dropFirst()
        }
    }

    /// - Parameter tasks: newest first.
    static func grouping(_ tasks: [TaskRecord], in calendar: Calendar = .current) -> [TaskGroup] {
        let whole = TaskStretch.folding(tasks)
        // About what a window shows at once.
        guard whole.count > 20 else { return [TaskGroup(month: nil, stretches: whole)] }
        return Dictionary(grouping: tasks) { calendar.dateInterval(of: .month, for: $0.startedAt)?.start ?? $0.startedAt }
            .sorted { $0.key > $1.key }
            .map { TaskGroup(month: $0.key, stretches: TaskStretch.folding($0.value)) }
    }
}
