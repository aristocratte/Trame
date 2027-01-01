import ProxmoxKit
import SwiftUI

/// Rules written once for the hosts and the machines that insert them. A group opens in place, on its rules.
struct SecurityGroupsBlock: View {
    let desk: ServerFirewallDesk
    let uses: SharedUses
    let context: RuleContext
    /// Opens the editor on a rule of a group.
    let write: (RuleDraft, FirewallDesk) -> Void
    @State private var opened: SecurityGroup.ID?
    @State private var writing: Writing?

    private struct Writing: Identifiable {
        let id = UUID()
        /// `nil` for a new one.
        let group: SecurityGroup?
    }

    var body: some View {
        let groups = desk.groups
        Block(title: "Groupes de sécurité", detail: groups.isEmpty ? nil : String(groups.count)) {
            if case .failed(let reason) = desk.supplies.groups { Explanation(text: reason) }
            if !groups.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(groups) { group in
                        row(group)
                        if opened == group.id, let rules = desk.desk(for: group.id) { content(rules).transition(.opacity) }
                    }
                }
            }
        } actions: {
            Button { writing = Writing(group: nil) } label: { Label("Créer un groupe", systemImage: "plus") }
                .buttonStyle(.secondary)
                .help("Des règles écrites une fois, à insérer dans plusieurs machines")
        }
        .sheet(item: $writing) { writing in
            SecurityGroupSheet(group: writing.group, others: groups.map(\.name).filter { $0 != writing.group?.name }) { name, comment in
                if let old = writing.group {
                    desk.ask { link throws(ProxmoxError) in try await link.renameSecurityGroup(old.name, to: name, comment: comment) }
                } else {
                    desk.ask { link throws(ProxmoxError) in try await link.addSecurityGroup(name, comment: comment) }
                }
                opened = nil
            }
        }
    }

    private func row(_ group: SecurityGroup) -> some View {
        let users = uses.users(ofGroup: group.name)
        return ListRow(symbol: "square.stack.3d.up", title: group.name, detail: [group.summary, SharedUses.place(users), group.comment].compactMap(\.self).joined(separator: "   ")) {
            Button(opened == group.id ? "Fermer" : "Règles") {
                desk.open(group.id)
                withAnimation(Motion.layout) { opened = opened == group.id ? nil : group.id }
            }
            .buttonStyle(.secondary)
            IconButton(symbol: "pencil", title: "Renommer", isFilled: false) { writing = Writing(group: group) }
            RemoveButton(title: "Supprimer", question: "Supprimer \(group.name) et ses règles\u{00A0}?", consequence: desk.isDoor(group.id) ? "Ce Mac ne pourra plus revenir\u{00A0}: il n’entre que par ses règles." : uses.warning(users)) {
                desk.ask { link throws(ProxmoxError) in try await link.removeSecurityGroup(group.name) }
            }
        }
    }

    private func content(_ rules: FirewallDesk) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            RuleList(desk: rules, context: context) { write($0, rules) }
            Button { write(RuleDraft(), rules) } label: { Label("Ajouter une règle", systemImage: "plus") }.buttonStyle(.secondary)
        }
        .padding(.leading, 46)
        .padding(.vertical, 6)
        .modifier(DoorWatch(desk: desk, watched: rules))
    }
}

/// The name of a group, and what it is for.
private struct SecurityGroupSheet: View {
    let group: SecurityGroup?
    let others: [String]
    let confirm: (_ name: String, _ comment: String) -> Void
    @State private var name: String
    @State private var comment: String

    init(group: SecurityGroup?, others: [String], confirm: @escaping (String, String) -> Void) {
        (self.group, self.others, self.confirm) = (group, others, confirm)
        (_name, _comment) = (State(initialValue: group?.name ?? ""), State(initialValue: group?.comment ?? ""))
    }

    var body: some View {
        let fault = Fault.found { () throws(Fault) in _ = try GroupText.checked(name, unlike: others) }
        SheetFrame(
            title: group?.name ?? "Nouveau groupe", symbol: "square.stack.3d.up", confirmation: group == nil ? "Créer" : "Enregistrer",
            isReady: fault == nil && (name, comment) != (group?.name ?? "", group?.comment ?? ""), width: 460
        ) {
            confirm(name.trimmingCharacters(in: .whitespaces), comment)
        } content: {
            Field(title: "Nom") { CheckedEntry(title: "Nom", text: $name, prompt: "web", fault: name.count < 2 ? nil : fault) }
            Field(title: "Commentaire") { TextEntry(title: "Commentaire", text: $comment) }
        }
    }
}
