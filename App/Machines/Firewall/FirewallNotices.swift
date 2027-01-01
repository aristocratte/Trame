import ProxmoxKit
import SwiftUI

/// Why nothing is filtered yet, and what to press for that to change.
struct HurdleNotice<Action: View>: View {
    let symbol: String
    let text: String
    @ViewBuilder let action: Action

    var body: some View {
        HStack(spacing: 12) {
            IconTile(symbol: symbol, tint: Theme.warning)
            Text(text)
                .font(.label)
                .foregroundStyle(Theme.ink)
            Spacer(minLength: 12)
            action.buttonStyle(.primary)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, Spacing.inset)
        .background(Theme.block, in: .rect(cornerRadius: Radius.block))
        .transition(.opacity)
    }
}

/// What has just been refused. A rule can be taken up again where it was left.
struct DeskRefusal: View {
    let desk: FirewallDesk
    let write: (RuleDraft) -> Void

    var body: some View {
        if let refusal = desk.state.refusal {
            RefusalNotice(reason: refusal.reason, correct: draft(of: refusal.change).map { draft in { write(draft) } }) { desk.state.dismissRefusal() }
        }
    }

    private func draft(of change: FirewallChange) -> RuleDraft? {
        switch change {
        case .addRule(let rule): RuleDraft(rule, isNew: true)
        // Its place may have become that of another rule.
        case .replaceRule(let rule) where desk.firewall.rules.indices.contains(rule.id): RuleDraft(rule)
        default: nil
        }
    }
}

extension ServerSession {
    /// Whose addresses those are: `192.168.1.120` is `home-lab`.
    var namesByAddress: [String: String] {
        var names: [String: String] = [:]
        for machine in snapshot?.machines ?? [] { for address in addresses[machine.id] ?? [] { names[address] = machine.name } }
        return names
    }
}
