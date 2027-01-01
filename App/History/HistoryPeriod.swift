import Foundation
import ProxmoxKit

/// How far back a chart looks, in French.
nonisolated extension HistorySpan {
    var title: String {
        switch self {
        case .hour: "1\u{00A0}h"
        case .day: "24\u{00A0}h"
        case .week: "7\u{00A0}j"
        case .month: "30\u{00A0}j"
        case .year: "1\u{00A0}an"
        }
    }

    var duration: TimeInterval {
        switch self {
        case .hour: 3600
        case .day: 86_400
        case .week: 7 * 86_400
        case .month: 30 * 86_400
        case .year: 365 * 86_400
        }
    }

    /// Between two averages of Proxmox VE 8. Version 9 keeps more of them.
    var usualStep: TimeInterval {
        switch self {
        case .hour: 60
        case .day: 1800
        case .week: 10_800
        case .month: 43_200
        case .year: 604_800
        }
    }

    /// Round moments to write under a chart, far enough from its edges for their labels.
    func ticks(in interval: DateInterval, calendar: Calendar = .current) -> [Date] {
        var calendar = calendar
        calendar.firstWeekday = 2
        let (component, step, anchor): (Calendar.Component, Int, Calendar.Component) = switch self {
        case .hour: (.minute, 10, .hour)
        case .day: (.hour, 4, .day)
        case .week: (.day, 1, .day)
        case .month: (.day, 7, .weekOfYear)
        case .year: (.month, 2, .year)
        }
        let margin = interval.duration * 0.04
        let first = calendar.dateInterval(of: anchor, for: interval.start)?.start ?? interval.start
        let moments = (0...).lazy
            .compactMap { calendar.date(byAdding: component, value: $0 * step, to: first) }
            .prefix { $0 <= interval.end - margin }
        return moments.filter { $0 >= interval.start + margin }
    }

    /// `16:30`, `lun. 22`, `22 déc.`, `déc.`
    func label(of tick: Date) -> String {
        switch self {
        case .hour, .day: tick.formatted(.dateTime.hour().minute().locale(.french))
        case .week: tick.formatted(.dateTime.weekday().day().locale(.french))
        case .month: tick.formatted(.dateTime.day().month().locale(.french))
        case .year: tick.formatted(.dateTime.month().locale(.french))
        }
    }

    /// As precise as the measures are: `16:42`, `lun. 22, 15:00`, `22 déc. 2026`.
    func moment(_ date: Date) -> String {
        let time = date.formatted(.dateTime.hour().minute().locale(.french))
        return switch self {
        case .hour: time
        case .day, .week: "\(date.formatted(.dateTime.weekday().day().locale(.french))), \(time)"
        case .month: "\(date.formatted(.dateTime.day().month().locale(.french))), \(time)"
        case .year: date.formatted(.dateTime.day().month().year().locale(.french))
        }
    }
}
