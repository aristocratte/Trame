import Foundation
import ProxmoxKit

/// What the copy tells, and to whom: the mail to root that Proxmox sets by itself, and whatever is added. Nothing ever leaves.
actor NotificationsCopy: NotificationsLink {
    private unowned let link: RecordedLink
    private var targets: [NotificationTarget]
    private var rules: [NotificationRule]
    private var databases: [MetricServer] = []

    init(beside link: RecordedLink) {
        self.link = link
        (targets, rules) = ([Self.mail(.builtIn)], [Self.all(.builtIn)])
    }

    /// What Proxmox starts with, and comes back to.
    private static func mail(_ origin: NotificationOrigin) -> NotificationTarget {
        var mail = NotificationTarget.Mail()
        mail.accounts = ["root@pam"]
        var target = NotificationTarget("mail-to-root", .mail(mail), origin: origin)
        target.comment = "Send mails to root@pam's email address"
        return target
    }

    private static func all(_ origin: NotificationOrigin) -> NotificationRule {
        var rule = NotificationRule("default-matcher", origin: origin)
        (rule.comment, rule.targets) = ("Route all notifications to mail-to-root", ["mail-to-root"])
        return rule
    }

    func notificationPlan() async throws(ProxmoxError) -> NotificationPlan {
        var plan = NotificationPlan()
        (plan.targets, plan.rules) = (targets, rules)
        plan.sort()
        plan.kinds = Set(NotificationTarget.Kind.allCases)
        plan.values = ["package-updates", "fencing", "replication", "vzdump", "system-mail"].map { .init(field: "type", text: $0) }
        plan.values += await link.snapshot().nodes.map { .init(field: "hostname", text: $0.id) }
        plan.values += try await link.parts.backupJobs.backupJobs().map { .init(field: "job-id", text: $0.id, comment: $0.comment) }
        return plan
    }

    // Targets

    func add(_ target: NotificationTarget, secrets: NotificationSecrets) throws(ProxmoxError) {
        try check(newName: target.id)
        try check(target)
        targets.append(target)
    }

    func change(_ target: NotificationTarget, to new: NotificationTarget, secrets: NotificationSecrets) throws(ProxmoxError) {
        guard let index = targets.firstIndex(where: { $0.id == target.id }) else { throw .rejected("endpoint '\(target.id)' not found") }
        try check(new)
        targets[index] = new
        if new.origin != .own { targets[index].origin = new == Self.mail(new.origin) ? .builtIn : .changedBuiltIn }
    }

    func remove(_ target: NotificationTarget) throws(ProxmoxError) {
        guard let index = targets.firstIndex(where: { $0.id == target.id }) else { throw .rejected("endpoint '\(target.id)' not found") }
        if targets[index].origin != .own { return targets[index] = Self.mail(.builtIn) }
        let users = rules.filter { $0.targets.contains(target.id) }.map(\.id)
        if !users.isEmpty { throw .rejected("cannot delete '\(target.id)', referenced by: \(users.joined(separator: ", "))") }
        targets.remove(at: index)
    }

    /// As if it left, unless the address can lead nowhere: a name in `.invalid`.
    func test(_ target: NotificationTarget.ID) async throws(ProxmoxError) {
        guard let known = targets.first(where: { $0.id == target }) else { throw .rejected("endpoint '\(target)' does not exist") }
        try? await Task.sleep(for: .seconds(0.9 * link.book.pace))
        let address = switch known.route {
        case .webhook(let webhook): webhook.address
        case .gotify(let server): server
        case .smtp(let smtp): smtp.server
        case .mail: ""
        }
        if let host = address.firstMatch(of: /[A-Za-z0-9.-]+\.invalid/)?.output {
            throw .rejected("Could not test target: could not notify via endpoint(s): \(target): Dns Failed: resolve dns name '\(host):443': failed to lookup address information: Name or service not known")
        }
    }

    private func check(_ target: NotificationTarget) throws(ProxmoxError) {
        if let mail = target.route.mail, mail.accounts.isEmpty, mail.addresses.isEmpty { throw .rejected("must at least provide one recipient, either in mailto or in mailto-user") }
    }

    /// Targets and rules share their names.
    private func check(newName name: String) throws(ProxmoxError) {
        if name.wholeMatch(of: /[A-Za-z][A-Za-z0-9_-]{1,31}/) == nil { throw .invalid("name", "invalid format - invalid configuration ID '\(name)'") }
        if targets.contains(where: { $0.id == name }) || rules.contains(where: { $0.id == name }) { throw .rejected("Cannot create '\(name)', an entity with the same name already exists") }
    }

    // Rules

    func add(_ rule: NotificationRule) throws(ProxmoxError) {
        try check(newName: rule.id)
        try check(rule)
        rules.append(rule)
    }

    func change(_ rule: NotificationRule, to new: NotificationRule) throws(ProxmoxError) {
        guard let index = rules.firstIndex(where: { $0.id == rule.id }) else { throw .rejected("matcher '\(rule.id)' not found") }
        try check(new)
        rules[index] = new
        if new.origin != .own { rules[index].origin = new == Self.all(new.origin) ? .builtIn : .changedBuiltIn }
    }

    func remove(_ rule: NotificationRule) throws(ProxmoxError) {
        guard let index = rules.firstIndex(where: { $0.id == rule.id }) else { throw .rejected("matcher '\(rule.id)' not found") }
        if rules[index].origin == .own { rules.remove(at: index) } else { rules[index] = Self.all(.builtIn) }
    }

    private func check(_ rule: NotificationRule) throws(ProxmoxError) {
        for target in rule.targets where !targets.contains(where: { $0.id == target }) { throw .rejected("endpoint '\(target)' does not exist") }
    }

    // Figures

    func metricServers() -> [MetricServer] { databases.sorted { $0.id < $1.id } }

    func add(_ server: MetricServer, token: String) throws(ProxmoxError) {
        if databases.contains(where: { $0.id == server.id }) { throw .rejected("Metric server '\(server.id)' already exists") }
        try reach(server)
        databases.append(server)
    }

    func change(_ server: MetricServer, to new: MetricServer, token: String) throws(ProxmoxError) {
        guard let index = databases.firstIndex(where: { $0.id == server.id }) else { throw .rejected("no such server '\(server.id)'") }
        try reach(new)
        databases[index] = new
    }

    func remove(_ server: MetricServer) { databases.removeAll { $0.id == server.id } }

    /// Proxmox knocks before it keeps anything, when there is somebody to answer.
    private func reach(_ server: MetricServer) throws(ProxmoxError) {
        if server.isOn, server.server.hasSuffix(".invalid") { throw .rejected("500 Can't connect to \(server.server):\(server.port) (Name or service not known)") }
    }
}
