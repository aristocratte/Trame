import ProxmoxKit
import SwiftUI

/// Who is asked for something more than a password.
struct FactorsBlock: View {
    let desk: AccountsDesk

    var body: some View {
        ReadingView(reading: desk.guarded) { guarded in
            Block(title: "Double authentification", detail: String(guarded.count)) {
                if !guarded.isEmpty {
                    VStack(spacing: 2) {
                        ForEach(guarded) { account in
                            if account.isLocked() { locked(account) }
                            ForEach(account.factors) { row(for: $0, of: account) }
                        }
                    }
                }
            } actions: {
                Button { desk.sheet = .factor(FactorDraft(for: .root)) } label: { Label("Ajouter", systemImage: "plus") }.buttonStyle(.secondary)
            }
        }
    }

    private func locked(_ account: GuardedAccount) -> some View {
        ListRow(symbol: "lock", tint: Theme.warning, title: "\(account.id) est bloqué", detail: account.lockedUntil.map { "Trop de codes faux, jusqu’au \($0.precise)" } ?? "Trop de codes faux") {
            Button("Débloquer") { desk.ask { link throws(ProxmoxError) in try await link.unlockFactors(of: account.id) } }.buttonStyle(.secondary)
        }
    }

    private func row(for factor: SecondFactor, of account: GuardedAccount) -> some View {
        let isLast = account.factors.count == 1
        let facts = ["\(account.id)", factor.comment, factor.createdAt.map { "depuis le \($0.inFull)" } ?? ""]
        return ListRow(symbol: factor.kind.symbol, tint: factor.isOn ? Theme.good : nil, title: factor.kind.title, detail: facts.filter { !$0.isEmpty }.joined(separator: "   ")) {
            // Proxmox has no switch for the codes on paper.
            if factor.kind != .recovery {
                Switch(title: "Demandé", isOn: Binding { factor.isOn } set: { isOn in desk.ask { link throws(ProxmoxError) in try await link.turn(factor, on: isOn, of: account.id) } })
            }
            RemoveButton(title: "Retirer", question: "Retirer «\u{00A0}\(factor.kind.title)\u{00A0}» à \(account.id)\u{00A0}?", consequence: isLast ? "Son mot de passe suffira pour entrer." : nil) {
                desk.ask { link throws(ProxmoxError) in try await link.remove(factor, of: account.id) }
            }
        }
    }
}
