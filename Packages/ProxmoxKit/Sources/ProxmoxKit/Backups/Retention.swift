import Foundation

/// How many backups of a machine are kept on a storage: `keep-last=3,keep-daily=7`. The others are deleted each time a new one has been made.
public struct Retention: Hashable, Sendable {
    /// Without the zeros, which say nothing.
    private var counts: [Span: Int] = [:]

    /// In the order Proxmox goes through them: each one only looks at what those before it have left.
    public enum Span: String, CaseIterable, Hashable, Sendable {
        /// Whenever they were made.
        case last
        // The latest one of each hour, day, ISO week, month or year that has some.
        case hourly, daily, weekly, monthly, yearly

        var option: String { "keep-\(rawValue)" }
    }

    public init(_ counts: [Span: Int] = [:]) {
        for (span, count) in counts { self[span] = count }
    }

    public subscript(span: Span) -> Int {
        get { counts[span] ?? 0 }
        set { counts[span] = newValue > 0 ? newValue : nil }
    }

    /// Without any number, Proxmox deletes nothing.
    public var keepsAll: Bool { counts.isEmpty }
}

extension Retention {
    init(_ fields: Fields) {
        for span in Span.allCases { self[span] = fields[span.option].flatMap(Int.init) ?? 0 }
    }

    /// `keep-all=1` when nothing is deleted.
    public var text: String {
        keepsAll ? "keep-all=1" : Span.allCases.filter { self[$0] > 0 }.map { "\($0.option)=\(self[$0])" }.joined(separator: ",")
    }
}

extension Retention {
    /// What becomes of the backups of a machine, made one after the other.
    public struct Course: Hashable, Sendable {
        /// Newest first.
        public let kept: [Date]
        /// Those that are gone, with the date of the backup that took their place.
        public let deleted: [Date: Date]
    }

    /// - Parameters:
    ///   - existing: those that are there already, in any order. Without the protected ones, which Proxmox neither counts nor deletes.
    ///   - runs: when the others are made, oldest first.
    public func course(of existing: [Date] = [], then runs: [Date], in timeZone: TimeZone) -> Course {
        if keepsAll { return Course(kept: (existing + runs).sorted(by: >), deleted: [:]) }
        let stamper = Stamper(timeZone)
        var stamps = existing.sorted(by: >).map(stamper.stamp)
        var deleted: [Date: Date] = [:]
        for run in runs {
            stamps.insert(stamper.stamp(run), at: 0)
            let marks = marks(of: stamps)
            for (stamp, isKept) in zip(stamps, marks) where !isKept { deleted[stamp.date] = run }
            stamps = zip(stamps, marks).filter(\.1).map(\.0)
        }
        return Course(kept: stamps.map(\.date), deleted: deleted)
    }

    /// Whether each one stays, the newest first. This is what Proxmox does, step by step.
    private func marks(of stamps: [Stamp]) -> [Bool] {
        var marks = [Bool?](repeating: nil, count: stamps.count)
        for span in Span.allCases where self[span] > 0 {
            let covered = Set(zip(stamps, marks).filter { $0.1 == true }.map { $0.0[span] })
            var found: Set<Int> = []
            for (index, stamp) in stamps.enumerated() where marks[index] == nil && !covered.contains(stamp[span]) {
                if found.contains(stamp[span]) {
                    marks[index] = false
                } else {
                    if found.count >= self[span] { break }
                    found.insert(stamp[span])
                    marks[index] = true
                }
            }
        }
        return marks.map { $0 ?? false }
    }
}

/// A date, and what tells its hour, its day, its week from another.
private struct Stamp {
    let date: Date
    let numbers: [Retention.Span: Int]

    subscript(span: Retention.Span) -> Int { numbers[span] ?? 0 }
}

private struct Stamper {
    private var calendar = Calendar(identifier: .iso8601)

    init(_ timeZone: TimeZone) { calendar.timeZone = timeZone }

    func stamp(_ date: Date) -> Stamp {
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .weekOfYear, .yearForWeekOfYear], from: date)
        let year = parts.year ?? 0
        let month = year * 12 + (parts.month ?? 0)
        let day = month * 32 + (parts.day ?? 0)
        return Stamp(date: date, numbers: [
            .last: Int(date.timeIntervalSince1970), .hourly: day * 24 + (parts.hour ?? 0), .daily: day,
            .weekly: (parts.yearForWeekOfYear ?? 0) * 54 + (parts.weekOfYear ?? 0), .monthly: month, .yearly: year,
        ])
    }
}
