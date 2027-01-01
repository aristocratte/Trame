import ProxmoxKit
import SwiftUI

/// One network card of a machine.
struct CardRow: View {
    let session: ServerSession
    let machine: Machine
    let file: MachineFile
    let card: NetworkCard
    /// The addresses of a machine say nothing of the card each belongs to.
    let isOnly: Bool
    /// It steps aside in a narrow window, and is then in the menu.
    let showsHardwareAddress: Bool
    let open: () -> Void

    var body: some View {
        let identity = CardIdentity(card, of: machine.kind, in: file.inventory.everything, found: isOnly ? session.addresses[machine.id] ?? [] : [])
        PartRow(file: file, option: card.id, symbol: card.isUnplugged ? "cable.connector.slash" : "network", title: identity.title, details: identity.facts) {
            VStack(alignment: .leading, spacing: 2) {
                if let address = identity.address {
                    Text(address.main).font(.label).foregroundStyle(Theme.ink).textSelection(.enabled)
                    if let note = address.note { Text(note).font(.small).foregroundStyle(Theme.secondary) }
                }
            }
            .monospacedDigit()
            .lineLimit(1)
            .frame(width: 150, alignment: .leading)
            if showsHardwareAddress {
                // Its place is kept while Proxmox has not made one up.
                ZStack {
                    if let address = card.hardwareAddress { CopyButton(text: address) }
                }
                .frame(width: 154, alignment: .leading)
            }
            HStack(spacing: 10) {
                Text("Pare-feu").font(.text).foregroundStyle(Theme.secondary)
                Switch(title: "Pare-feu \(card.id.withDe)", isOn: file.binding(.hasFirewall(card.id)))
            }
            .fixedSize()
        } actions: {
            IconButton(symbol: "slider.horizontal.3", title: "Options", action: open)
            if file.inventory.presence(of: card.id) == .planned {
                IconButton(symbol: "xmark", title: "Ne pas ajouter", action: remove)
            } else {
                IconMenu(title: "Autres actions") {
                    if !showsHardwareAddress, let address = card.hardwareAddress {
                        CommandItem(title: "Copier \(address)", symbol: "square.on.square") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(address, forType: .string)
                        }
                    }
                    CommandItem(title: card.isUnplugged ? "Rebrancher le câble" : "Débrancher le câble", symbol: card.isUnplugged ? "cable.connector" : "cable.connector.slash") {
                        file[.isUnplugged(card.id)] = !card.isUnplugged
                    }
                    CommandItem(title: "Retirer", symbol: "minus.circle", perform: remove)
                }
            }
        }
    }

    private func remove() {
        withAnimation(Motion.state) { file[card.id] = nil }
    }
}
