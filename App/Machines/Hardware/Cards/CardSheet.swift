import ProxmoxKit
import SwiftUI

/// Everything about one network card.
struct CardSheet: View {
    let session: ServerSession
    let machine: Machine
    let file: MachineFile
    /// `nil` for a new card.
    let slot: NetworkCard.ID?

    @State private var draft: PartDraft
    /// Apart from the draft until they are complete: Proxmox has no way to write half of one.
    @State private var hardwareAddress: String
    @State private var trunks: String
    @State private var four: Addressing
    @State private var six: Addressing

    init(session: ServerSession, machine: Machine, file: MachineFile, slot: NetworkCard.ID?) {
        (self.session, self.machine, self.file, self.slot) = (session, machine, file, slot)
        let draft = slot.map { PartDraft(slot: $0, in: file.configuration) } ?? .newCard(for: machine.kind, in: file.inventory.everything, on: session.offers[machine.node]?.bridges ?? [])
        _draft = State(initialValue: draft)
        _hardwareAddress = State(initialValue: draft[.hardwareAddress(of: draft.slot, in: machine.kind)])
        _trunks = State(initialValue: draft[.trunks(of: draft.slot)])
        _four = State(initialValue: Addressing(.four, of: draft))
        _six = State(initialValue: Addressing(.six, of: draft))
    }

    var body: some View {
        SheetFrame(title: slot.map { "Carte réseau \($0)" } ?? "Nouvelle carte réseau", symbol: "network", confirmation: slot == nil ? "Ajouter" : "Valider", isReady: isReady, width: 600, confirm: confirm) {
            form
        }
        .environment(nil as MachineFile?)
    }

    @ViewBuilder private var form: some View {
        Field(title: "Pont") { BridgeCards(bridges: session.offers[machine.node]?.bridges, machine: machine, selection: $draft.setting { .bridge(of: $0) }) }
        HStack(alignment: .top, spacing: 16) {
            if isContainer {
                Field(title: "Nom") {
                    CheckedEntry(title: "Nom", text: $draft.setting { .cardName(of: $0) }, prompt: "eth0", check: nameCheck)
                        .help("Celui de la carte dans le conteneur")
                }
            } else {
                Field(title: "Modèle") {
                    PickerField(title: "Modèle", selection: $draft.setting { .cardModel(of: $0) }, choices: CardModel.choices)
                }
            }
            Field(title: "Adresse MAC") {
                CheckedEntry(title: "Adresse MAC", text: $hardwareAddress, prompt: "Automatique", check: HardwareAddress.check(hardwareAddress))
            }
            Field(title: "VLAN") {
                NumberEntry(title: "VLAN", value: $draft.setting { .vlan(of: $0) }, range: VLANList.numbers, prompt: "Aucun")
            }
            .frame(width: 96)
        }
        if isContainer {
            HStack(alignment: .top, spacing: 16) {
                AddressingField(addressing: $four, neighbour: session.offers[machine.node]?.bridges.first { $0.name == draft[.bridge(of: draft.slot)] }?.address)
                AddressingField(addressing: $six)
            }
        }
        OptionGrid(minimum: 230) {
            SwitchRow(OptionEntry(.hasFirewall(draft.slot), "Pare-feu", "shield"), isOn: $draft.setting { .hasFirewall($0) })
            SwitchRow(OptionEntry(.isUnplugged(draft.slot), "Câble branché", "cable.connector"), isOn: Binding { !draft[.isUnplugged(draft.slot)] } set: { draft[.isUnplugged(draft.slot)] = !$0 })
            if isContainer, session.version.isAtLeast("9.1") {
                SwitchRow(OptionEntry(.isAddressedByHost(draft.slot), "Adresse gérée par le serveur", "server.rack"), isOn: $draft.setting { .isAddressedByHost($0) })
                    .help("Host managed\u{00A0}: pour un conteneur sans rien pour régler son réseau lui-même.")
            }
        }
        AdvancedFold {
            HStack(alignment: .top, spacing: 16) {
                Field(title: "Débit maximal") {
                    NumberEntry(title: "Débit maximal", value: $draft.setting { .rate(of: $0) }, unit: "Mo/s", prompt: "Illimité")
                }
                .frame(width: 112)
                Field(title: "MTU") {
                    NumberEntry(title: "MTU", value: $draft.setting { .mtu(of: $0) }, range: isContainer ? 64...65_535 : 1...65_520, prompt: "1500")
                        .disabled(!canSetMTU)
                        .help(canSetMTU ? isContainer ? "" : "1 pour celle du pont" : "Avec le modèle VirtIO")
                }
                .frame(width: 96)
                if !isContainer {
                    Field(title: "Files") {
                        NumberEntry(title: "Files", value: $draft.setting { .queues(of: $0) }, range: 0...64, prompt: "1")
                            .help("Multiqueue\u{00A0}: une file par cœur de la machine, pour un réseau très chargé.")
                    }
                    .frame(width: 80)
                }
                Field(title: "VLAN admis") {
                    CheckedEntry(title: "VLAN admis", text: $trunks, prompt: "Tous", check: VLANList.check(trunks, in: machine.kind))
                        .help("Trunks\u{00A0}: les VLAN que la machine peut utiliser elle-même.")
                }
            }
        }
    }

    private var isContainer: Bool { machine.kind == .container }
    private var canSetMTU: Bool { isContainer || draft[.cardModel(of: draft.slot)] == "virtio" }

    private var nameCheck: TypingCheck {
        let others = file.inventory.everything.networkCards(in: .container).filter { $0.id != draft.slot }.map(\.name)
        return .cardName(draft[.cardName(of: draft.slot)], besides: others)
    }

    private var isReady: Bool {
        guard HardwareAddress.check(hardwareAddress).isAcceptable, VLANList.check(trunks, in: machine.kind).isAcceptable else { return false }
        return !isContainer || nameCheck == .valid && four.isAcceptable && six.isAcceptable
    }

    private func confirm() {
        var card = draft
        card[.hardwareAddress(of: card.slot, in: machine.kind)] = HardwareAddress.tidy(hardwareAddress)
        card[.trunks(of: card.slot)] = VLANList.tidy(trunks)
        if !canSetMTU { card[.mtu(of: card.slot)] = nil }
        if isContainer {
            four.write(in: &card)
            six.write(in: &card)
        }
        withAnimation(Motion.state) { file.plug(card) }
    }
}

extension PartDraft {
    /// A card like those that are there already, protected by the firewall as Proxmox suggests.
    nonisolated static func newCard(for kind: Machine.Kind, in configuration: Configuration, on bridges: [HostOffer.Bridge]) -> PartDraft {
        let cards = configuration.networkCards(in: kind)
        var draft = PartDraft(slot: configuration.freeSlot(of: "net", below: 32) ?? "net0")
        let slot = draft.slot
        if kind == .container {
            let names = Set(cards.map(\.name))
            draft[.cardName(of: slot)] = (0...).lazy.map { "eth\($0)" }.first { !names.contains($0) } ?? "eth0"
            draft[.address(of: slot, in: kind)] = "dhcp"
        } else {
            // Written even when it is the usual one: an option cannot start with nothing.
            draft[.bridge(of: slot)] = "vmbr0"
            draft[.cardModel(of: slot)] = CardModel.usual(in: configuration)
        }
        draft[.bridge(of: slot)] = cards.first?.bridge ?? bridges.first?.name ?? "vmbr0"
        draft[.hasFirewall(slot)] = true
        return draft
    }
}
