import ProxmoxKit
import SwiftUI

/// Where accounts are kept, and how Proxmox makes sure of who enters.
struct RealmsBlock: View {
    let desk: AccountsDesk
    let accounts: Accounts

    var body: some View {
        ReadingView(reading: desk.realms) { realms in
            Block(title: "Domaines de connexion", detail: String(realms.count)) {
                VStack(spacing: 2) { ForEach(realms) { row(for: $0) } }
            } actions: {
                AddMenu {
                    ForEach([RealmDefinition.Kind.ldap, .ad, .openid], id: \.self) { kind in
                        CommandItem(title: "\(kind.title)…", symbol: kind.symbol) { desk.sheet = .realm(RealmDraft(new: kind)) }
                    }
                }
            }
        }
    }

    private func row(for realm: RealmDefinition) -> some View {
        let members = accounts.users.filter { $0.id.realm == realm.id }
        // The words of the usual two are those of Proxmox, in English.
        let facts = (realm.kind.isBuiltIn ? [realm.id] : [realm.kind.title, realm.server + realm.issuer, realm.comment]) + [
            members.isEmpty ? "" : "\(members.count) compte\(members.count > 1 ? "s" : "")", realm.isDefault ? "proposé en premier" : "",
        ]
        return ListRow(symbol: realm.kind.symbol, title: realm.kind.isBuiltIn ? realm.kind.title : realm.id, detail: facts.filter { !$0.isEmpty }.joined(separator: "   ")) {
            if realm.kind.isDirectory { Button("Synchroniser…") { desk.sheet = .sync(realm) }.buttonStyle(.secondary) }
            IconMenu(title: "Autres actions") {
                if !realm.kind.isBuiltIn, realm.kind != .other { CommandItem(title: "Modifier…", symbol: "slider.horizontal.3") { desk.sheet = .realm(RealmDraft(realm)) } }
                CommandItem(title: "Proposer en premier", symbol: "text.line.first.and.arrowtriangle.forward", obstacle: realm.isDefault ? "C’est déjà fait" : nil) {
                    var first = realm
                    first.isDefault = true
                    desk.ask { [first] link throws(ProxmoxError) in try await link.change(realm, to: first, secret: "", isTried: false) }
                }
                if !realm.kind.isBuiltIn {
                    // As if its accounts were gone: none of them enters any more.
                    CommandItem(title: "Supprimer…", symbol: "trash", obstacle: desk.obstacle(to: members.map { .remove($0.id) })) { desk.sheet = .loss(loss(of: realm, members)) }
                }
            }
        }
    }

    private func loss(of realm: RealmDefinition, _ members: [Account]) -> AccountsSheet.Loss {
        let names = members.map(\.id.description).formatted(.list(type: .and).locale(.french))
        return .init(title: "Supprimer \(realm.id)", consequence: members.isEmpty ? "Ses réglages sont perdus." : "Plus aucun de ses comptes n’entrera\u{00A0}: \(names).", name: realm.id, confirmation: "Supprimer") { [desk] in
            desk.ask { link throws(ProxmoxError) in try await link.remove(realm) }
        }
    }
}
