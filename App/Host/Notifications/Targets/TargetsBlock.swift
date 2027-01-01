import ProxmoxKit
import SwiftUI

/// Where the server can send what it has to say, and whether it gets there.
struct TargetsBlock: View {
    let desk: NotificationsDesk
    let content: NotificationsDesk.Content

    var body: some View {
        Block(title: "Destinations", detail: String(content.plan.targets.count)) {
            VStack(spacing: 2) { ForEach(content.plan.targets) { TargetRow(desk: desk, content: content, target: $0) } }
        }
    }
}

private struct TargetRow: View {
    let desk: NotificationsDesk
    let content: NotificationsDesk.Content
    let target: NotificationTarget

    var body: some View {
        let facts = [target.channel.title == target.title ? nil : target.channel.title, target.place(knowing: content.accounts), flaw]
        ListRow(symbol: target.channel.symbol, tint: !target.isOn ? nil : flaw == nil ? Theme.good : Theme.warning, title: target.title, detail: facts.compactMap(\.self).filter { !$0.isEmpty }.joined(separator: "   ")) {
            trial
            if !content.plan.reaches(target.id) { Button("Y envoyer…") { desk.sheet = .rule(NotificationRuleDraft(telling: [.failedBackup], to: target.id, among: content.plan)) }.buttonStyle(.secondary) }
            Button("Essayer") { desk.test(target) }.buttonStyle(.secondary).disabled(desk.trials[target.id] == .running)
            IconButton(symbol: "slider.horizontal.3", title: "Modifier") { desk.sheet = .target(TargetDraft(target)) }
            Switch(title: "Active", isOn: Binding { target.isOn } set: { isOn in
                var new = target
                new.isOn = isOn
                desk.ask { [new] parts throws(ProxmoxError) in try await parts.notifications.change(target, to: new, secrets: NotificationSecrets()) }
            })
            OriginMenu(origin: target.origin, question: "Supprimer \(target.title)\u{00A0}?", consequence: loss) {
                if target.origin == .own { desk.remove(target, from: content.plan) } else { desk.ask { parts throws(ProxmoxError) in try await parts.notifications.remove(target) } }
            }
        }
    }

    @ViewBuilder private var trial: some View {
        switch desk.trials[target.id] {
        case .running: Text("Essai…").font(.text).foregroundStyle(Theme.secondary)
        // The mail of the server takes everything, and only finds out later whether it can be delivered.
        case .left(let date): StateText(text: "\(target.channel == .mail ? "Confié au serveur" : "Parti") à \(date.brief)", color: Theme.good)
        case .failed: StateText(text: "Pas parti", color: Theme.danger)
        case nil: EmptyView()
        }
    }

    /// Why nothing would arrive.
    private var flaw: String? {
        if !content.plan.reaches(target.id) { return "Aucune règle n’y mène" }
        guard case .mail(let mail) = target.route, mail.addresses.isEmpty else { return nil }
        let silent = mail.accounts.filter { id in content.accounts.contains { $0.id.description == id && $0.mail.isEmpty } }
        return silent.count == mail.accounts.count ? "\(silent.joined(separator: ", ")) n’a pas d’adresse mail" : nil
    }

    private var loss: String? {
        let rules = content.plan.rules.filter { $0.origin == .own && $0.targets == [target.id] }
        return rules.isEmpty ? nil : "Cette règle disparaît avec elle\u{00A0}: \(rules.map { "« \(content.plan.sentence(for: $0)) »" }.joined(separator: ", "))."
    }
}
