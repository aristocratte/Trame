import Foundation

/// What goes where. Proxmox calls it a matcher.
public struct NotificationRule: Hashable, Sendable, Identifiable {
    /// `default-matcher`. Proxmox never changes it, and no target can have the same.
    public var id: String
    public var comment = ""
    public var isOn = true
    /// Without any, it takes everything.
    public var conditions: [Condition] = []
    /// One condition is enough, instead of all of them.
    public var isAnyEnough = false
    /// Takes what does not meet the conditions.
    public var isInverted = false
    public var targets: [NotificationTarget.ID] = []
    public var origin: NotificationOrigin

    public enum Condition: Hashable, Sendable {
        case severity(Set<NotificationSeverity>)
        /// `type`, `hostname`, `job-id`
        case field(String, Test)
        /// `mon..fri 8:00-18:00`: often some `NotificationHours`.
        case hours(String)
        /// Written in JSON, since version 9. Kept as it is.
        case expression(String)
    }

    public enum Test: Hashable, Sendable {
        case among([String])
        /// An expression that is found somewhere in the value: `^backup-`
        case pattern(String)
    }

    public init(_ id: String, origin: NotificationOrigin = .own) { (self.id, self.origin) = (id, origin) }
}

public enum NotificationSeverity: String, CaseIterable, Hashable, Sendable {
    case info, notice, warning, error
    /// The mail of the system, which does not say.
    case unknown
}

/// Some days of the week, from one time to another: `mon..fri 08:00-18:00`
public struct NotificationHours: Hashable, Sendable {
    public var days: Set<Weekday>
    public var start: Rhythm.Time
    /// Never before the start: a night takes two of them.
    public var end: Rhythm.Time

    public init(days: Set<Weekday> = Set(Weekday.allCases), start: Rhythm.Time, end: Rhythm.Time) { (self.days, self.start, self.end) = (days, start, end) }

    /// `8-12`, `sat,sun 9:30-17:00`
    public init?(_ text: String) {
        guard let match = text.wholeMatch(of: /\s*(?:([a-z.,]+)\s+)?([0-9]{1,2})(?::([0-9]{2}))?\s*-\s*([0-9]{1,2})(?::([0-9]{2}))?\s*/.ignoresCase()),
              let start = Self.time(match.2, match.3), let end = Self.time(match.4, match.5), start.minutes <= end.minutes,
              case .week(let days) = Rhythm(match.1.map { "\($0) 00:00" } ?? "00:00")?.days else { return nil }
        self.init(days: days, start: start, end: end)
    }

    private static func time(_ hour: Substring, _ minute: Substring?) -> Rhythm.Time? { Rhythm.Time(hour: Int(hour) ?? 0, minute: minute.flatMap { Int($0) } ?? 0) }

    /// As Proxmox reads it.
    public var text: String { "\(Rhythm(days: .week(days), time: start).schedule)-\(end.text)" }

    func contain(_ day: Weekday, _ minutes: Int) -> Bool { days.contains(day) && start.minutes <= minutes && minutes <= end.minutes }
}

extension Rhythm.Time {
    /// Since midnight.
    public var minutes: Int { hour * 60 + minute }
}

extension NotificationRule {
    init(_ entry: Payload) throws(ProxmoxError) {
        self.init(try entry["name"].decode(), origin: try NotificationOrigin(entry))
        (comment, isOn, targets) = (try entry["comment"].decodeIfPresent() ?? "", try entry["disable"].decodeIfPresent() != true, try entry["target"].texts())
        (isAnyEnough, isInverted) = (try entry["mode"].decodeIfPresent() == "any", try entry["invert-match"].decodeIfPresent() ?? false)
        conditions = try entry["match-severity"].texts().map { text throws(ProxmoxError) in
            .severity(Set(try Self.parts(of: text).map { part throws(ProxmoxError) in
                guard let severity = NotificationSeverity(rawValue: part) else { throw .unexpectedResponse("\(entry.path).match-severity: \(part)") }
                return severity
            }))
        }
        conditions += try entry["match-field"].texts().map { text throws(ProxmoxError) in
            guard let match = text.wholeMatch(of: /(exact|regex):([^=]+)=(.*)/) else { throw .unexpectedResponse("\(entry.path).match-field: \(text)") }
            return .field(String(match.2), match.1 == "regex" ? .pattern(String(match.3)) : .among(Self.parts(of: String(match.3))))
        }
        conditions += try entry["match-calendar"].texts().map(Condition.hours)
        if let expression: String = try entry["expression"].decodeIfPresent() { conditions.append(.expression(expression)) }
    }

    private static func parts(of text: String) -> [String] { text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) } }

    var options: NotificationOptions {
        var options = NotificationOptions()
        options.set("comment", comment)
        options.set("disable", isOn ? nil : "1")
        options.set("mode", isAnyEnough ? "any" : "all")
        options.set("invert-match", isInverted ? "1" : nil)
        options.set("target", targets)
        options.set("match-severity", conditions.compactMap { if case .severity(let severities) = $0 { NotificationSeverity.allCases.filter(severities.contains).map(\.rawValue).joined(separator: ",") } else { nil } })
        options.set("match-field", conditions.compactMap {
            switch $0 {
            case .field(let name, .among(let values)): "exact:\(name)=\(values.joined(separator: ","))"
            case .field(let name, .pattern(let pattern)): "regex:\(name)=\(pattern)"
            case .severity, .hours, .expression: nil
            }
        })
        options.set("match-calendar", conditions.compactMap { if case .hours(let hours) = $0 { hours } else { nil } })
        options.set("expression", conditions.compactMap { if case .expression(let expression) = $0 { expression } else { nil } })
        return options
    }
}
