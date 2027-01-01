/// Everything a server has been told about telling: where, what goes there, and what there is to choose from.
public struct NotificationPlan: Hashable, Sendable {
    public var targets: [NotificationTarget] = []
    public var rules: [NotificationRule] = []
    /// What it can send with.
    public var kinds: Set<NotificationTarget.Kind> = []
    /// What the fields of a notification can hold: the hosts, the scheduled backups.
    public var values: [FieldValue] = []

    public struct FieldValue: Hashable, Sendable {
        /// `type`, `hostname`, `job-id`
        public let field: String
        public let text: String
        public let comment: String

        public init(field: String, text: String, comment: String = "") { (self.field, self.text, self.comment) = (field, text, comment) }
    }

    public init() {}

    /// By name, Proxmox's own last.
    public mutating func sort() {
        targets.sort { ($0.origin == .own ? 0 : 1, $0.id) < ($1.origin == .own ? 0 : 1, $1.id) }
        rules.sort { ($0.origin == .own ? 0 : 1, $0.id) < ($1.origin == .own ? 0 : 1, $1.id) }
    }

    /// Whether at least one rule that is on leads there.
    public func reaches(_ target: NotificationTarget.ID) -> Bool { rules.contains { $0.isOn && $0.targets.contains(target) } }

    /// How often somebody hears of an event that happens on one of these hosts.
    public func audience(of event: NotificationEvent, on hosts: [Node.ID]) -> Audience {
        let open = Set(targets.filter(\.isOn).map(\.id))
        let useful = rules.filter { $0.isOn && !open.isDisjoint(with: $0.targets) }
        let heard = event.occurrences(on: hosts, jobs: values.filter { $0.field == "job-id" }.map(\.text), moments: useful.flatMap(\.moments)).map { occurrence in useful.contains { $0.takes(occurrence) } }
        return heard.allSatisfy(\.self) ? .always : heard.contains(true) ? .sometimes : .nobody
    }

    public enum Audience: Hashable, Sendable {
        case nobody
        /// Not at every hour, not from every host, or not for every job.
        case sometimes
        case always
    }
}

/// What Proxmox tells of by itself.
public enum NotificationEvent: CaseIterable, Hashable, Sendable {
    case failedBackup, doneBackup, failedReplication, lostHost, updates, systemMail

    /// `vzdump`
    public var type: String {
        switch self {
        case .failedBackup, .doneBackup: "vzdump"
        case .failedReplication: "replication"
        case .lostHost: "fencing"
        case .updates: "package-updates"
        case .systemMail: "system-mail"
        }
    }

    public var severity: NotificationSeverity {
        switch self {
        case .failedBackup, .failedReplication, .lostHost: .error
        case .doneBackup, .updates: .info
        case .systemMail: .unknown
        }
    }

    /// Every way it can happen that a rule could tell apart.
    func occurrences(on hosts: [Node.ID], jobs: [String], moments: [NotificationOccurrence.Moment]) -> [NotificationOccurrence] {
        // A backup made by hand has no job.
        let jobs: [String?] = type == "vzdump" ? [nil] + jobs : [nil]
        return hosts.flatMap { host in
            jobs.flatMap { job in
                ([.init(day: .monday, minutes: 0)] + moments).map { moment in
                    NotificationOccurrence(severity: severity, fields: ["type": type, "hostname": host].merging(job.map { ["job-id": $0] } ?? [:]) { $1 }, moment: moment)
                }
            }
        }
    }
}

/// One event, as the rules see it.
struct NotificationOccurrence {
    struct Moment {
        let day: Weekday
        /// Since midnight.
        let minutes: Int
    }

    let severity: NotificationSeverity
    let fields: [String: String]
    let moment: Moment
}

extension NotificationRule {
    /// As Proxmox decides it.
    func takes(_ occurrence: NotificationOccurrence) -> Bool {
        // Without a condition, nothing is inverted either.
        if conditions.isEmpty { return true }
        let isMet = isAnyEnough ? conditions.contains { $0.isMet(by: occurrence) } : conditions.allSatisfy { $0.isMet(by: occurrence) }
        return isMet != isInverted
    }

    /// Just before, at, and just after each hour it looks at, on every day.
    fileprivate var moments: [NotificationOccurrence.Moment] {
        conditions.flatMap { condition -> [NotificationOccurrence.Moment] in
            guard case .hours(let text) = condition, let hours = NotificationHours(text) else { return [] }
            // A day has no minute before its first one, nor after its last.
            let minutes = [hours.start.minutes - 1, hours.start.minutes, hours.end.minutes, hours.end.minutes + 1].filter((0..<1_440).contains)
            return Weekday.allCases.flatMap { day in minutes.map { .init(day: day, minutes: $0) } }
        }
    }
}

extension NotificationRule.Condition {
    fileprivate func isMet(by occurrence: NotificationOccurrence) -> Bool {
        switch self {
        case .severity(let severities): severities.contains(occurrence.severity)
        case .field(let name, .among(let values)): occurrence.fields[name].map(values.contains) ?? false
        case .field(let name, .pattern(let pattern)): occurrence.fields[name].map { value in (try? Regex(pattern)).map { value.contains($0) } ?? false } ?? false
        case .hours(let text): NotificationHours(text)?.contain(occurrence.moment.day, occurrence.moment.minutes) ?? true
        // For Proxmox to say. Nobody is alarmed for what is not known.
        case .expression: true
        }
    }
}
