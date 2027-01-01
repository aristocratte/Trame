import ProxmoxKit
import SwiftUI

/// The network cards of a machine.
struct CardsBlock: View, OptionHolder {
    let session: ServerSession
    let machine: Machine
    let file: MachineFile

    private enum Sheet: Hashable, Identifiable {
        case new
        case card(NetworkCard.ID)

        var id: Self { self }
    }

    @State private var sheet: Sheet?
    @State private var width = 0.0

    static func entries(for kind: Machine.Kind) -> [OptionEntry] {
        [OptionEntry(
            .bridge(of: "net0"), "Cartes réseau", "network",
            keywords: "network interface ethernet eth0 bridge pont vmbr vlan tag trunk mac adresse ip dhcp slaac passerelle gateway firewall pare-feu câble link rate débit mtu multiqueue virtio e1000"
        )]
    }

    var body: some View {
        let cards = file.inventory.everything.networkCards(in: machine.kind)
        Block(title: "Réseau", detail: cards.isEmpty ? "Aucune carte" : String(cards.count)) {
            if !cards.isEmpty {
                VStack(spacing: 2) {
                    ForEach(cards) { card in
                        CardRow(session: session, machine: machine, file: file, card: card, isOnly: cards.count == 1, showsHardwareAddress: width >= 820) { sheet = .card(card.id) }
                    }
                }
                .found(by: Self.entries(for: machine.kind))
                .onGeometryChange(for: Double.self) { Double($0.size.width) } action: { width = $0 }
            }
        } actions: {
            Button { sheet = .new } label: { Label("Ajouter", systemImage: "plus") }
                .buttonStyle(.secondary)
                .invites(to: cards.isEmpty ? Self.entries(for: machine.kind) : [])
        }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .new: CardSheet(session: session, machine: machine, file: file, slot: nil)
            case .card(let slot): CardSheet(session: session, machine: machine, file: file, slot: slot)
            }
        }
    }
}
