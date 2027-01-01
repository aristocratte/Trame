import ProxmoxKit
import SwiftUI

/// What goes where, in sentences, and what nobody would hear of.
struct NotificationRulesBlock: View {
    let desk: NotificationsDesk
    let content: NotificationsDesk.Content
    let hosts: [Node.ID]

    var body: some View {
        let plan = content.plan
        Block(title: "Qui reçoit quoi") {
            VStack(spacing: 2) {
                ForEach(plan.rules) { NotificationRuleRow(desk: desk, plan: plan, rule: $0) }
                silence("Personne n’est prévenu", .nobody)
                silence("Personne n’est prévenu dans certains cas", .sometimes)
                ForEach(content.strays) { stray($0) }
            }
        } actions: {
            Button { desk.sheet = .rule(NotificationRuleDraft(telling: [.failedBackup], among: plan)) } label: { Label("Nouvelle règle", systemImage: "plus") }
                .buttonStyle(.secondary)
                .disabled(plan.targets.isEmpty)
        }
    }

    @ViewBuilder private func silence(_ title: String, _ audience: NotificationPlan.Audience) -> some View {
        let events = NotificationEvent.possible(among: hosts).filter { content.plan.audience(of: $0, on: hosts) == audience }
        if !events.isEmpty {
            // Something that fails unheard is worse than something that goes well.
            ListRow(symbol: "bell.slash", tint: events.contains { $0.severity == .error } ? Theme.warning : nil, title: title, detail: events.map(\.words).formatted(.list(type: .and).locale(.french)).sentence) {
                Button("Prévenir…") { desk.sheet = .rule(NotificationRuleDraft(telling: events, among: content.plan)) }.buttonStyle(.secondary).disabled(content.plan.targets.isEmpty)
            }
        }
    }

    /// A scheduled backup made to write its own mails, or to say nothing.
    private func stray(_ job: BackupJob) -> some View {
        ListRow(
            symbol: "calendar.badge.exclamationmark", tint: Theme.warning, title: "La sauvegarde « \(job.rhythm) » ne suit pas ces règles",
            detail: job.notice == .nobody ? "Elle ne prévient personne" : "Elle écrit elle-même à \(job.recipients.isEmpty ? "root" : job.recipients)"
        ) {
            Button("Suivre ces règles") {
                var new = job
                (new.notice, new.recipients) = (.notifications, "")
                desk.ask { [new] parts throws(ProxmoxError) in try await parts.backupJobs.change(job, to: new) }
            }
            .buttonStyle(.secondary)
        }
    }
}

private struct NotificationRuleRow: View {
    let desk: NotificationsDesk
    let plan: NotificationPlan
    let rule: NotificationRule

    var body: some View {
        let kinds = rule[field: "type"] ?? []
        let isUseful = plan.targets.contains { $0.isOn && rule.targets.contains($0.id) }
        ListRow(symbol: kinds.count == 1 ? EventKind(kinds[0]).symbol : "bell", tint: !rule.isOn ? nil : isUseful ? Theme.good : Theme.warning, title: plan.sentence(for: rule), detail: about) {
            IconButton(symbol: "slider.horizontal.3", title: "Modifier") { desk.sheet = .rule(NotificationRuleDraft(rule)) }
            Switch(title: "Active", isOn: Binding { rule.isOn } set: { isOn in
                var new = rule
                new.isOn = isOn
                desk.ask { [new] parts throws(ProxmoxError) in try await parts.notifications.change(rule, to: new) }
            })
            OriginMenu(origin: rule.origin, question: "Supprimer cette règle\u{00A0}?", consequence: nil) { desk.ask { parts throws(ProxmoxError) in try await parts.notifications.remove(rule) } }
        }
    }

    private var about: String {
        switch rule.origin {
        case .own: rule.comment.isEmpty ? rule.id : rule.comment
        case .builtIn: "Règle de Proxmox"
        case .changedBuiltIn: "Règle de Proxmox, modifiée"
        }
    }
}
