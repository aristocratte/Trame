import ProxmoxKit
import SwiftUI

/// All that has been granted on the server, from the whole of it down to one machine.
struct GrantsBlock: View {
    let desk: AccountsDesk
    let accounts: Accounts
    let machines: [Machine]

    var body: some View {
        Block(title: "Accès donnés", detail: String(accounts.grants.count)) {
            if !accounts.grants.isEmpty { VStack(spacing: 2) { ForEach(accounts.grants) { row(for: $0) } } }
        } actions: {
            Button { desk.sheet = .grant(GrantDraft()) } label: { Label("Donner un accès", systemImage: "plus") }.buttonStyle(.secondary)
        }
    }

    private func row(for grant: AccessGrant) -> some View {
        let meaning = accounts.meaning(of: grant)
        let obstacle = desk.obstacle(to: [.revoke(grant)])
        // What it is about, and nothing under it: only the path says that without a doubt.
        let place = grant.reachesBelow || !grant.place.hasContents ? grant.place.title(among: machines) : "Seulement \(grant.path)"
        return AccessRow(
            holder: grant.holder, name: grant.holder == desk.own ? "Trame" : nil, title: meaning?.title ?? grant.role, detail: meaning?.detail, role: meaning == nil ? nil : grant.role, share: meaning?.share,
            origin: place
        ) {
            IconButton(symbol: "pencil", title: "Changer cet accès", isFilled: false) { desk.sheet = .grant(GrantDraft(grant)) }
            RemoveButton(title: "Retirer", question: "Retirer cet accès à \(grant.holder.title)\u{00A0}?", consequence: "\(meaning?.title ?? grant.role)\u{00A0}: \(place)") { desk.send([.revoke(grant)]) }
                .held(by: obstacle, title: "Retirer")
        }
        .transition(.opacity)
    }
}
