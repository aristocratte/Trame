import ProxmoxKit
import SwiftUI

/// Gives a name to an address or to several, or changes what a name stands for.
struct SavedAddressSheet: View {
    let desk: FirewallDesk
    /// `nil` for a new one.
    let saved: SavedAddress?
    /// Proxmox does not follow a new name into the rules: one they use has to stay.
    let isUsed: Bool

    @State private var isSet: Bool
    @State private var name: String
    @State private var address = ""
    @State private var entries: [AddressSet.Entry] = []
    @State private var typed = ""
    @State private var comment: String

    init(desk: FirewallDesk, saved: SavedAddress?, isUsed: Bool) {
        (self.desk, self.saved, self.isUsed) = (desk, saved, isUsed)
        _name = State(initialValue: saved?.name ?? "")
        switch saved {
        case .alias(let alias):
            (_isSet, _comment, _address) = (State(initialValue: false), State(initialValue: alias.comment ?? ""), State(initialValue: alias.address))
        case .set(let set):
            (_isSet, _comment, _entries) = (State(initialValue: true), State(initialValue: set.comment ?? ""), State(initialValue: set.entries))
        case nil:
            (_isSet, _comment) = (State(initialValue: false), State(initialValue: ""))
        }
    }

    var body: some View {
        SheetFrame(
            title: saved?.name ?? "Enregistrer une adresse", symbol: isSet ? "square.stack" : "tag", confirmation: "Enregistrer",
            isReady: changes?.isEmpty == false && (typed.isEmpty || !isSet)
        ) {
            if let changes { desk.ask(changes) }
        } content: {
            if saved == nil {
                Segments(choices: [Choice(false, "Une adresse ou un réseau"), Choice(true, "Plusieurs")], selection: $isSet)
                    .help("Proxmox appelle la première un alias, les autres un ensemble (IPSet).")
            }
            HStack(alignment: .top, spacing: 12) {
                Field(title: "Nom") {
                    CheckedEntry(
                        title: "Nom", text: $name, prompt: isSet ? "maison" : "bureau",
                        fault: name.count < 2 ? nil : Fault.found { () throws(Fault) in _ = try checkedName() }
                    )
                    .disabled(isUsed)
                    .help(isUsed ? "Des règles s’en servent sous ce nom" : "")
                }
                .frame(width: isSet ? nil : 180)
                if !isSet {
                    Field(title: "Adresse") {
                        CheckedEntry(
                            title: "Adresse", text: $address, prompt: "192.168.1.42 ou 192.168.1.0/24",
                            fault: address.isEmpty ? nil : Fault.found { () throws(Fault) in _ = try AddressText.named(address) }
                        )
                    }
                }
            }
            if isSet { AddressSetEditor(entries: $entries, typed: $typed) }
            Field(title: "Commentaire") { TextEntry(title: "Commentaire", text: $comment) }
        }
        .animation(Motion.layout, value: isSet)
    }

    /// Aliases and sets live apart: one of each may have the same name.
    private func checkedName() throws(Fault) -> String {
        let others = isSet ? desk.firewall.addressSets.map(\.name) : desk.firewall.aliases.map(\.name)
        return try NameText.checked(name, unlike: others.filter { $0 != saved?.name })
    }

    /// `nil` as long as something is missing or wrong.
    private var changes: [FirewallChange]? {
        guard let name = try? checkedName() else { return nil }
        guard isSet else {
            guard let address = try? AddressText.named(address) else { return nil }
            let alias = FirewallAlias(name: name, address: address, comment: comment.isEmpty ? nil : comment)
            guard case .alias(let old) = saved else { return [.addAlias(alias)] }
            return alias == old ? [] : [.replaceAlias(old.name, by: alias)]
        }
        guard case .set(let old) = saved else {
            return entries.isEmpty ? nil : [.addSet(name: name, comment: comment)] + entries.map { .addAddress($0, to: name) }
        }
        return old.changes(toHold: entries) + (name == old.name && comment == old.comment ?? "" ? [] : [.renameSet(old.name, to: name, comment: comment)])
    }
}

/// The addresses of a set, added one after the other.
private struct AddressSetEditor: View {
    @Binding var entries: [AddressSet.Entry]
    /// The one on its way in. As long as there is one, Return adds it rather than closing the sheet.
    @Binding var typed: String

    var body: some View {
        Field(title: "Adresses") {
            VStack(spacing: 6) {
                ForEach(Array(entries.enumerated()), id: \.element.address) { index, entry in
                    HStack(spacing: 8) {
                        Text(entry.address)
                            .font(.label)
                            .monospacedDigit()
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        TextEntry(title: "Commentaire de \(entry.address)", text: Binding { entry.comment ?? "" } set: { comment in
                            entries[index] = .init(address: entry.address, isExcluded: entry.isExcluded, comment: comment.isEmpty ? nil : comment)
                        }, prompt: "Commentaire")
                        .frame(width: 150)
                        Segments(choices: [Choice(false, "Incluse"), Choice(true, "Exclue")], selection: Binding { entry.isExcluded } set: { isExcluded in
                            entries[index] = .init(address: entry.address, isExcluded: isExcluded, comment: entry.comment)
                        })
                        IconButton(symbol: "xmark", title: "Enlever \(entry.address)", isFilled: false) {
                            withAnimation(Motion.layout) { entries.removeAll { $0.address == entry.address } }
                        }
                    }
                    .frame(height: 34)
                    .transition(.opacity)
                }
                HStack(alignment: .top, spacing: 8) {
                    CheckedEntry(title: "Nouvelle adresse", text: $typed, prompt: "192.168.1.42 ou 192.168.1.0/24", fault: typed.isEmpty ? nil : fault).onSubmit(add)
                    Button("Ajouter", action: add)
                        .buttonStyle(.secondary)
                        .disabled(typed.isEmpty || fault != nil)
                }
            }
        }
    }

    private var fault: String? {
        Fault.found { () throws(Fault) in
            let address = try AddressText.inSet(typed)
            if entries.contains(where: { $0.address == address }) { throw Fault("\(address) y est déjà") }
        }
    }

    private func add() {
        guard fault == nil, let address = try? AddressText.inSet(typed) else { return }
        withAnimation(Motion.layout) { entries.append(.init(address: address)) }
        typed = ""
    }
}
