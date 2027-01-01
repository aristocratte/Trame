import ProxmoxKit
import SwiftUI

/// The names people have given to addresses, to use them in rules: aliases for one, sets for several.
struct SavedAddressesBlock: View {
    let desk: FirewallDesk
    /// What becomes of the rules that use a name, `bureau` or `+maison`, without it. `nil` when there is none.
    let use: (String) -> String?
    /// Where a name is used, when that is not on the page.
    var place: (String) -> String? = { _ in nil }
    /// What Proxmox does by itself with a set of this name.
    var meaning: (AddressSet) -> String? = { _ in nil }
    @State private var writing: Writing?

    private struct Writing: Identifiable {
        let id = UUID()
        let saved: SavedAddress?
    }

    var body: some View {
        let (aliases, sets) = (desk.firewall.aliases, desk.firewall.addressSets)
        let count = aliases.count + sets.count
        Block(title: "Adresses enregistrées", detail: count == 0 ? nil : String(count)) {
            if count > 0 {
                VStack(spacing: 2) {
                    ForEach(aliases) { alias in
                        row(.alias(alias), symbol: "tag", details: [alias.address, place(alias.name), alias.comment], removal: .removeAlias(alias.name))
                    }
                    ForEach(sets) { set in
                        let entries = set.entries.isEmpty ? ["Vide"] : set.entries.map { $0.isExcluded ? "sauf \($0.address)" : $0.address }
                        row(.set(set), symbol: "square.stack", details: [meaning(set)] + entries + [place("+\(set.name)"), set.comment], removal: .removeSet(set.name))
                    }
                }
            }
        } actions: {
            Button { writing = Writing(saved: nil) } label: { Label("Enregistrer une adresse", systemImage: "plus") }
                .buttonStyle(.secondary)
        }
        .sheet(item: $writing) { writing in
            SavedAddressSheet(desk: desk, saved: writing.saved, isUsed: writing.saved.map { use($0.reference) != nil } ?? false)
        }
    }

    private func row(_ saved: SavedAddress, symbol: String, details: [String?], removal: FirewallChange) -> some View {
        ListRow(symbol: symbol, title: saved.name, detail: details.compactMap(\.self).joined(separator: "   ")) {
            IconButton(symbol: "pencil", title: "Modifier", isFilled: false) { writing = Writing(saved: saved) }
            RemoveButton(title: "Supprimer", question: "Supprimer \(saved.name)\u{00A0}?", consequence: use(saved.reference)) { desk.ask(removal) }
        }
        .transition(.opacity)
    }
}

/// Something addresses are saved under.
nonisolated enum SavedAddress: Equatable {
    case alias(FirewallAlias)
    case set(AddressSet)

    var name: String {
        switch self {
        case .alias(let alias): alias.name
        case .set(let set): set.name
        }
    }

    /// How a rule speaks of it.
    var reference: String {
        switch self {
        case .alias(let alias): alias.name
        case .set(let set): "+\(set.name)"
        }
    }
}

nonisolated extension Firewall {
    /// - Parameter name: `bureau`, or `+maison` for a set.
    func rules(using name: String) -> [FirewallRule] {
        rules.filter { rule in rule.places.contains { $0.caseInsensitiveCompare(name) == .orderedSame } }
    }
}

nonisolated extension FirewallRule {
    /// Where it comes from and where it goes, without what Proxmox adds to a name of this machine.
    var places: [String] { [source, destination].compactMap { $0?.replacing("guest/", with: "") } }
}

nonisolated extension AddressSet {
    /// What goes first, so that an address can come back excluded.
    func changes(toHold wanted: [Entry]) -> [FirewallChange] {
        entries.filter { !wanted.contains($0) }.map { .removeAddress($0.address, from: name) } + wanted.filter { !entries.contains($0) }.map { .addAddress($0, to: name) }
    }
}
