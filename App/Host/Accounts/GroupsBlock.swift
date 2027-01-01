import ProxmoxKit
import SwiftUI

/// Accounts put together, so that something can be granted to all of them at once.
struct GroupsBlock: View {
    let desk: AccountsDesk
    let accounts: Accounts

    var body: some View {
        Block(title: "Groupes", detail: String(accounts.groups.count)) {
            if !accounts.groups.isEmpty { VStack(spacing: 2) { ForEach(accounts.groups) { row(for: $0) } } }
        } actions: {
            Button { desk.sheet = .group(GroupDraft()) } label: { Label("Ajouter", systemImage: "plus") }.buttonStyle(.secondary)
        }
    }

    private func row(for group: AccountGroup) -> some View {
        let members = accounts.members(of: group.id).map(\.id.description)
        let obstacle = desk.obstacle(to: [.removeGroup(group.id)])
        return ListRow(symbol: "person.2", title: group.name, detail: [members.isEmpty ? "Personne" : members.joined(separator: ", "), group.comment].filter { !$0.isEmpty }.joined(separator: "   ")) {
            IconButton(symbol: "slider.horizontal.3", title: "Modifier \(group.name)") { desk.sheet = .group(GroupDraft(group, members: Set(members))) }
            RemoveButton(title: "Supprimer", question: "Supprimer le groupe \(group.name)\u{00A0}?", consequence: "Ses membres perdent les accès donnés au groupe.") { desk.send([.removeGroup(group.id)]) }
                .held(by: obstacle, title: "Supprimer")
        }
    }
}

nonisolated struct GroupDraft: Hashable {
    /// `nil` for a new one.
    let origin: AccountGroup?
    var group: AccountGroup
    /// `camille@pve`
    var members: [String]

    init(_ group: AccountGroup? = nil, members: Set<String> = []) { (origin, self.group, self.members) = (group, group ?? AccountGroup(""), members.sorted()) }

    func check(among accounts: Accounts) -> TypingCheck { origin != nil ? .valid : .name(group.name, taken: accounts.groups.map(\.name)) }

    /// Who is in it is written on each account: only those that come or go change.
    func changes(in accounts: Accounts) -> [AccountsChange] {
        let own: [AccountsChange] = origin == nil ? [.addGroup(group)] : origin == group ? [] : [.updateGroup(group)]
        return own + accounts.users.compactMap { user in
            var new = user
            if members.contains("\(user.id)") { new.groups.insert(group.name) } else { new.groups.remove(group.name) }
            return new == user ? nil : .update(new)
        }
    }
}

struct GroupSheet: View {
    let desk: AccountsDesk
    let accounts: Accounts
    @State var draft: GroupDraft

    var body: some View {
        let changes = draft.changes(in: accounts)
        let obstacle = desk.obstacle(to: changes)
        SheetFrame(
            title: draft.origin.map { "Modifier \($0.name)" } ?? "Nouveau groupe", symbol: "person.2", confirmation: draft.origin == nil ? "Créer le groupe" : "Enregistrer",
            isReady: draft.check(among: accounts) == .valid && !changes.isEmpty && obstacle == nil
        ) {
            desk.send(changes, from: .group(draft))
        } content: {
            if draft.origin == nil { Field(title: "Nom") { CheckedEntry(title: "Nom", text: $draft.group.name, prompt: "famille", check: draft.check(among: accounts)) } }
            Field(title: "Membres") { ToggleSet(choices: accounts.users.map { Choice("\($0.id)", "\($0.id)") }, selection: $draft.members) }
            Field(title: "Note") { TextEntry(title: "Note", text: $draft.group.comment) }
            if let obstacle { Explanation(text: obstacle) }
        }
    }
}

nonisolated extension TypingCheck {
    /// What Proxmox takes as the name of a group, of a role or of a pool.
    static func name(_ text: String, taken: [String], extra: String = "") -> TypingCheck {
        if text.isEmpty { return .empty }
        if taken.contains(text) { return .wrong("Ce nom est déjà pris") }
        return text.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) || "-_.\(extra)".contains($0) } ? .valid : .wrong("Lettres sans accent, chiffres, points et tirets")
    }
}
