import ProxmoxKit
import SwiftUI

/// What Proxmox is paid for on this host, or nothing.
struct SubscriptionBlock: View {
    @State private var desk: SystemDesk<HostSubscription>
    @State private var typed: Edited<String>?

    init(host: Host) { _desk = State(initialValue: SystemDesk(host) { link, node throws(ProxmoxError) in try await link.subscription(of: node) }) }

    var body: some View {
        DeskBlock(title: "Abonnement", desk: desk) { subscription in
            OptionGrid(minimum: 280) {
                FactRow(title: "État", symbol: "checkmark.seal") { StateText(text: subscription.state.words.text, color: subscription.state.words.color).help(subscription.message ?? "") }
                if let product = subscription.product { FactRow(title: "Formule", symbol: "tag") { Text(product) } }
                if let key = subscription.key { FactRow(title: "Clé", symbol: "key") { Text(key) } }
                if let ends = subscription.ends { FactRow(title: "Jusqu’au", symbol: "calendar") { Text(ends.inFull) } }
            }
        } actions: { subscription in
            if subscription.key == nil {
                Button("Entrer une clé") { typed = Edited("") }.buttonStyle(.secondary)
            } else {
                IconMenu(title: "Autres actions") {
                    CommandItem(title: "Vérifier à nouveau", symbol: "arrow.clockwise") { desk.ask("Vérification") { link, node throws(ProxmoxError) in try await link.checkSubscription(of: node) } }
                    CommandItem(title: "Changer de clé…", symbol: "key") { typed = Edited("") }
                    CommandItem(title: "Retirer la clé", symbol: "trash") { desk.ask { link, node throws(ProxmoxError) in try await link.removeSubscription(of: node) } }
                }
            }
        }
        .sheet(item: $typed) { SubscriptionKeySheet(key: $0.value, send: send) }
    }

    private func send(_ key: String) {
        desk.ask("Vérification", correct: { typed = Edited(key) }) { link, node throws(ProxmoxError) in try await link.set(subscriptionKey: key, of: node) }
    }
}

private struct SubscriptionKeySheet: View {
    @State var key: String
    let send: (String) -> Void

    var body: some View {
        let wanted = key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        SheetFrame(title: "Clé d’abonnement", symbol: "key", confirmation: "Enregistrer", isReady: HostSubscription.isKey(wanted), width: 460) {
            send(wanted)
        } content: {
            CheckedEntry(title: "Clé", text: $key, prompt: "pve1c-0123456789", check: SystemChecks.subscriptionKey(wanted))
        }
    }
}

nonisolated extension HostSubscription.State {
    var words: (text: String, color: Color) {
        switch self {
        case .active: ("Actif", Theme.good)
        case .none: ("Aucun", Theme.muted)
        case .new: ("Pas encore vérifié", Theme.warning)
        case .expired: ("Terminé", Theme.danger)
        case .suspended: ("Suspendu", Theme.danger)
        case .invalid: ("Refusé", Theme.danger)
        }
    }
}
