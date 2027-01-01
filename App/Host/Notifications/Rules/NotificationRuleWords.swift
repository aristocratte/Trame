import Foundation
import ProxmoxKit

nonisolated extension NotificationPlan {
    /// `Les sauvegardes qui échouent vont à Téléphone`
    func sentence(for rule: NotificationRule) -> String {
        let subject = subject(of: rule)
        let names = rule.targets.map { id in targets.first { $0.id == id }?.title ?? id }.formatted(.list(type: .and).locale(.french))
        let verb = subject.isPlural ? "vont" : "va"
        return "\(subject.text) \(names.isEmpty ? "ne \(verb) nulle part" : "\(verb) à \(names)")".sentence
    }

    private func subject(of rule: NotificationRule) -> (text: String, isPlural: Bool) {
        if rule.conditions.isEmpty { return ("tout", false) }
        if rule.conditions.contains(where: { if case .expression = $0 { true } else { false } }) { return ("ce que choisit son expression", false) }
        // One is enough: each is said for itself.
        let parts = rule.isAnyEnough ? rule.conditions.map { phrase([$0]) } : [phrase(rule.conditions)]
        let text = parts.map(\.text).joined(separator: ", ou ")
        if rule.isInverted { return ("tout sauf \(text)", false) }
        return (text.isEmpty ? "tout" : parts.allSatisfy(\.standsAlone) ? text : "tout \(text)", parts.count > 1 || parts[0].isPlural)
    }

    /// What meets all of the conditions: `les sauvegardes qui échouent sur aris`
    private func phrase(_ conditions: [NotificationRule.Condition]) -> (text: String, isPlural: Bool, standsAlone: Bool) {
        var rest = conditions
        var words: [String] = []
        let kinds = rest.firstIndex { if case .field("type", .among) = $0 { true } else { false } }.map { rest.remove(at: $0) }
        let severity = rest.firstIndex { if case .severity = $0 { true } else { false } }.map { rest.remove(at: $0) }
        if case .field(_, .among(let types)) = kinds { words.append(types.map { "les \(EventKind($0).plural)" }.formatted(.list(type: .and).locale(.french))) }
        if case .severity(let severities) = severity { words.append(severities.words(ofSeveral: kinds != nil)) }
        words += rest.map { condition in
            switch condition {
            case .severity(let severities): "de gravité \(severities.names)"
            case .field("hostname", .among(let hosts)): "sur \(hosts.formatted(.list(type: .or).locale(.french)))"
            case .field("job-id", .among(let jobs)): "de \(jobs.map { "«\u{00A0}\(jobName($0))\u{00A0}»" }.formatted(.list(type: .or).locale(.french)))"
            case .field(let name, .among(let values)): "dont \(name) est \(values.formatted(.list(type: .or).locale(.french)))"
            case .field(let name, .pattern(let pattern)): "dont \(name) correspond à \(pattern)"
            case .hours(let text): NotificationHours(text)?.words ?? "à \(text)"
            case .expression: ""
            }
        }
        return (words.joined(separator: " "), kinds != nil, kinds != nil || severity != nil)
    }

    /// Those of the scheduled backups say little: `backup-5e1f0c2a-77b1`
    func jobName(_ id: String) -> String { values.first { $0.field == "job-id" && $0.text == id }.flatMap { $0.comment.isEmpty ? nil : $0.comment } ?? id }
}

/// A kind of event, as the field `type` tells it.
nonisolated struct EventKind: Hashable {
    let id: String
    init(_ id: String) { self.id = id }

    /// Those of Proxmox, the most useful first.
    static let known = ["vzdump", "package-updates", "system-mail", "replication", "fencing"].map(EventKind.init)

    var plural: String {
        switch id {
        case "vzdump": "sauvegardes"
        case "package-updates": "mises à jour"
        case "system-mail": "mails du système"
        case "replication": "réplications"
        case "fencing": "serveurs isolés"
        default: "«\u{00A0}\(id)\u{00A0}»"
        }
    }

    var symbol: String {
        switch id {
        case "vzdump": "externaldrive.badge.timemachine"
        case "package-updates": "arrow.down.circle"
        case "system-mail": "envelope"
        case "replication": "arrow.triangle.2.circlepath"
        case "fencing": "bolt.horizontal"
        default: "bell"
        }
    }
}

nonisolated extension NotificationSeverity {
    var title: String {
        switch self {
        case .info: "Information"
        case .notice: "À savoir"
        case .warning: "Attention"
        case .error: "Échec"
        case .unknown: "Non précisée"
        }
    }
}

nonisolated extension Set<NotificationSeverity> {
    fileprivate var names: String { NotificationSeverity.allCases.filter(contains).map { $0.title.lowercased() }.formatted(.list(type: .or).locale(.french)) }

    /// `qui échouent` after what they are about, `ce qui échoue` alone.
    fileprivate func words(ofSeveral isPlural: Bool) -> String {
        if self == [.error] { return isPlural ? "qui échouent" : "ce qui échoue" }
        if self == [.warning, .error] { return isPlural ? "qui posent problème" : "ce qui pose problème" }
        if self == [.info] || self == [.info, .notice] { return isPlural ? "qui se passent bien" : "ce qui se passe bien" }
        return isPlural ? "de gravité \(names)" : "ce qui est de gravité \(names)"
    }
}

nonisolated extension NotificationHours {
    /// `du lundi au vendredi de 08:00 à 18:00`
    var words: String {
        let start = Rhythm(String(text.prefix { $0 != "-" }))?.words.lowercased().replacing(" à ", with: " de ") ?? ""
        return "\(start) à \(end.text)"
    }
}

nonisolated extension NotificationEvent {
    var words: String {
        switch self {
        case .failedBackup: "les sauvegardes ratées"
        case .doneBackup: "les sauvegardes réussies"
        case .failedReplication: "les réplications ratées"
        case .lostHost: "les serveurs isolés"
        case .updates: "les mises à jour disponibles"
        case .systemMail: "les mails du système"
        }
    }

    /// A server alone neither copies its machines to another, nor is isolated from any.
    static func possible(among hosts: [Node.ID]) -> [NotificationEvent] { allCases.filter { hosts.count > 1 || $0 != .failedReplication && $0 != .lostHost } }
}
