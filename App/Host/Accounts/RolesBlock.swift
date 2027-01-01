import ProxmoxKit
import SwiftUI

/// The roles made here. Those of Proxmox never change: they are where one starts from, and what one chooses among to give an access.
struct RolesBlock: View {
    let desk: AccountsDesk
    let accounts: Accounts

    var body: some View {
        let roles = accounts.roles.filter { !$0.isBuiltIn }
        Block(title: "Rôles", detail: String(roles.count)) {
            if !roles.isEmpty { VStack(spacing: 2) { ForEach(roles) { row(for: $0) } } }
        } actions: {
            Button { desk.sheet = .role(RoleDraft()) } label: { Label("Ajouter", systemImage: "plus") }.buttonStyle(.secondary)
        }
    }

    private func row(for role: AccessRole) -> some View {
        let obstacle = desk.obstacle(to: [.removeRole(role.id)])
        let uses = accounts.grants.count { $0.role == role.name }
        return ListRow(symbol: "slider.horizontal.3", title: role.name, detail: RoleMeaning(role, among: accounts.roles, at: .server).detail) {
            IconButton(symbol: "slider.horizontal.3", title: "Modifier \(role.name)") { desk.sheet = .role(RoleDraft(role)) }
            RemoveButton(title: "Supprimer", question: "Supprimer le rôle \(role.name)\u{00A0}?", consequence: uses == 0 ? nil : uses == 1 ? "Un accès donné avec lui sera perdu." : "\(uses) accès donnés avec lui seront perdus.") { desk.send([.removeRole(role.id)]) }
                .held(by: obstacle, title: "Supprimer")
        }
    }
}

nonisolated struct RoleDraft: Hashable {
    /// `nil` for a new one.
    let origin: AccessRole?
    var name: String
    /// `VM.Audit`
    var privileges: [String]

    init(_ role: AccessRole? = nil) { (origin, name, privileges) = (role, role?.name ?? "", role?.privileges ?? []) }

    func check(among roles: [AccessRole]) -> TypingCheck {
        if origin != nil { return .valid }
        if name.uppercased().hasPrefix("PVE") { return .wrong("PVE est réservé aux rôles de Proxmox") }
        return .name(name, taken: roles.map(\.name))
    }

    var change: AccountsChange {
        let role = AccessRole(name: name, privileges: privileges.sorted())
        return origin == nil ? .addRole(role) : .updateRole(role)
    }
}

struct RoleSheet: View {
    let desk: AccountsDesk
    let roles: [AccessRole]
    @State var draft: RoleDraft
    /// The role a new one was started from.
    @State private var model: String?

    var body: some View {
        let obstacle = desk.obstacle(to: [draft.change])
        SheetFrame(
            title: draft.origin.map { "Modifier \($0.name)" } ?? "Nouveau rôle", symbol: "slider.horizontal.3", confirmation: draft.origin == nil ? "Créer le rôle" : "Enregistrer",
            isReady: draft.check(among: roles) == .valid && !draft.privileges.isEmpty && Set(draft.privileges) != draft.origin.map { Set($0.privileges) } && obstacle == nil, width: 680
        ) {
            desk.send([draft.change], from: .role(draft))
        } content: {
            if draft.origin == nil {
                FieldGrid {
                    Field(title: "Nom") { CheckedEntry(title: "Nom", text: $draft.name, prompt: "Sauvegardes", check: draft.check(among: roles)) }
                    Field(title: "Partir de") {
                        PickerField(title: "Partir de", selection: $model, choices: [Choice(nil, "Rien")] + roles.map { Choice($0.name, $0.name) })
                            .onChange(of: model) { draft.privileges = roles.first { $0.name == model }?.privileges ?? [] }
                    }
                }
            }
            if let obstacle { Explanation(text: obstacle) }
            // The one that has them all says which there are.
            let all = roles.map(\.privileges).max { $0.count < $1.count } ?? []
            ForEach(AccessArea.allCases, id: \.self) { area in choices(area.title, among: all.filter { AccessArea(of: $0) == area }) }
            choices("Accès", among: all.filter { AccessArea(of: $0) == nil })
        }
    }

    @ViewBuilder private func choices(_ title: String, among privileges: [String]) -> some View {
        let known = PrivilegeWords.all.map(\.name)
        let sorted = privileges.sorted { (known.firstIndex(of: $0) ?? .max, $0) < (known.firstIndex(of: $1) ?? .max, $1) }
        if !privileges.isEmpty { Field(title: title) { ToggleSet(choices: sorted.map { Choice($0, PrivilegeWords.of($0).words.sentence) }, selection: $draft.privileges) } }
    }
}
