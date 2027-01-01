import ProxmoxKit
import SwiftUI

/// What the first card of a new machine is plugged into, and the address it takes there.
struct NetworkEssentials: View {
    /// `nil` until the server has said them.
    let bridges: [HostOffer.Bridge]?
    let draft: NewMachine
    @FocusState.Binding var focus: DraftPlace?

    var body: some View {
        let file = draft.file
        let cards = file.configuration.networkCards(in: draft.kind)
        Block(title: Metric.network.title, detail: cards.count > 1 ? "\(cards.count) cartes" : nil) {
            VStack(spacing: 2) {
                if let slot = cards.first?.id {
                    OptionRow(OptionEntry(.bridge(of: slot), "Pont", "cable.connector")) {
                        BridgeName(bridges: bridges, selection: file.binding(.bridge(of: slot))).frame(width: 224)
                    }
                    if draft.kind == .container {
                        CardAddressRow(
                            entry: OptionEntry(.address(of: slot, in: .container), "Adresse", "network"), version: .four, slot: slot, kind: .container, file: file,
                            neighbour: bridges?.first { $0.name == file[.bridge(of: slot)] }?.address
                        )
                        .focused($focus, equals: .address)
                        .id(DraftPlace.address)
                    }
                    NumberRow(OptionEntry(.vlan(of: slot), "VLAN", "tag"), value: file.binding(.vlan(of: slot)), range: VLANList.numbers, prompt: "Aucun")
                }
                Spacer(minLength: 0)
            }
        } actions: {
            if cards.isEmpty {
                Button { withAnimation(Motion.layout) { file.plug(.newCard(for: draft.kind, in: file.configuration, on: bridges ?? [])) } } label: {
                    Label("Ajouter une carte", systemImage: "plus")
                }
                .buttonStyle(.secondary)
            }
        }
    }
}

/// `vmbr0   192.168.1.125/24`: chosen among several, named when there is only one, typed when the account may not list them.
private struct BridgeName: View {
    let bridges: [HostOffer.Bridge]?
    @Binding var selection: String

    var body: some View {
        if let bridges, bridges.count > 1 || bridges.count == 1 && bridges[0].name != selection {
            PickerField(title: "Pont", selection: $selection, choices: bridges.map { Choice($0.name, Self.words(for: $0)) })
        } else if let bridge = bridges?.first {
            Text(Self.words(for: bridge)).font(.text).monospacedDigit().foregroundStyle(Theme.secondary).lineLimit(1).frame(maxWidth: .infinity, alignment: .trailing)
        } else {
            TextEntry(title: "Pont", text: $selection, prompt: "vmbr0")
        }
    }

    private static func words(for bridge: HostOffer.Bridge) -> String {
        [bridge.name, bridge.comment ?? bridge.address].compactMap(\.self).joined(separator: "   ")
    }
}
