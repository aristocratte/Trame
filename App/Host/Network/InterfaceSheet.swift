import ProxmoxKit
import SwiftUI

/// Everything about one interface of a host.
struct InterfaceSheet: View {
    enum Subject: Identifiable {
        case new(HostInterface)
        case change(HostInterface)

        var interface: HostInterface { switch self { case .new(let interface), .change(let interface): interface } }
        var id: String { interface.name }
    }

    let host: Host
    let desk: NetworkDesk
    let subject: Subject
    /// Apart from the rest: an interface never changes its name.
    @State private var name: String
    @State private var interface: HostInterface
    @Environment(\.dismiss) private var dismiss

    init(host: Host, desk: NetworkDesk, subject: Subject) {
        (self.host, self.desk, self.subject) = (host, desk, subject)
        _name = State(initialValue: subject.interface.name)
        _interface = State(initialValue: subject.interface)
    }

    private static let modes = [
        Choice("active-backup", "Une carte, l’autre en secours"), Choice("802.3ad", "LACP, avec un commutateur qui le gère"), Choice("balance-alb", "Répartition sans commutateur"),
        Choice("balance-tlb", "Répartition des envois"), Choice("balance-rr", "Chacune son tour"), Choice("balance-xor", "Selon le destinataire"), Choice("broadcast", "Tout partout"),
    ]

    var body: some View {
        SheetFrame(title: isNew ? interface.newcomer : "\(interface.nature) \(name)", symbol: interface.symbol, confirmation: isNew ? "Ajouter" : "Enregistrer", isReady: isReady, width: 600) {
            send()
        } content: {
            HStack(alignment: .top, spacing: 16) {
                if isNew {
                    Field(title: "Nom") { CheckedEntry(title: "Nom", text: $name, prompt: interface.kind == .vlan ? "eno1.10" : "", check: InterfaceName.check(name, besides: network.names)) }
                        .help(interface.kind == .vlan ? "Celui de la carte ou du pont, un point, et le numéro du VLAN" : "")
                }
                Field(title: "Commentaire") { TextEntry(title: "Commentaire", text: $interface.comment) }
            }
            parts
            HStack(alignment: .top, spacing: 16) {
                address("IPv4", .four, $interface.address, $interface.gateway, "192.168.1.10/24")
                address("IPv6", .six, $interface.address6, $interface.gateway6, "2001:db8::10/64")
            }
            AnswerRow(title: "Active dès le démarrage du serveur", symbol: "power") { Switch(title: "Active dès le démarrage du serveur", isOn: $interface.startsWithHost) }
            AdvancedFold {
                Field(title: "MTU") { NumberEntry(title: "MTU", value: $interface.mtu, range: 1280...65_520, prompt: "1500").frame(width: 120) }
            }
        } aside: {
            if !isNew, interface.kind != .card {
                let users = (desk.guests[name] ?? []).map(\.machine.name)
                ConfirmButton(question: "Supprimer \(name)\u{00A0}?", consequence: "Rien ne change avant « Appliquer ».", confirmation: "Supprimer") {
                    dismiss()
                    desk.ask { [interface = subject.interface, node = host.id] link throws(ProxmoxError) in try await link.remove(interface, from: node) }
                } label: { Label("Supprimer", systemImage: "trash") }
                .buttonStyle(.secondary)
                .disabled(!users.isEmpty)
                .help(users.isEmpty ? "" : "Utilisé par \(Set(users).sorted().joined(separator: ", "))")
            }
        }
    }

    /// What it is built on.
    @ViewBuilder private var parts: some View {
        switch interface.kind {
        case .bridge:
            Field(title: "Cartes, pour sortir du serveur") { cards($interface.ports) }
            AnswerRow(title: "Un VLAN par machine", symbol: "tag") { Switch(title: "Un VLAN par machine", isOn: $interface.isVLANAware) }.help("VLAN aware")
            if interface.isVLANAware {
                Field(title: "VLAN admis") { CheckedEntry(title: "VLAN admis", text: $interface.vlans, prompt: "2-4094", check: VLANList.check(interface.vlans, in: .virtualMachine)) }
            }
        case .bond:
            Field(title: "Cartes") { cards($interface.members) }
            Field(title: "Façon de les partager") { PickerField(title: "Façon de les partager", selection: $interface.mode, choices: Self.modes) }
            if ["802.3ad", "balance-xor"].contains(interface.mode) {
                Field(title: "Répartir selon") {
                    Segments(choices: [Choice("", "Carte"), Choice("layer2+3", "Carte et adresse"), Choice("layer3+4", "Adresse et port")], selection: $interface.hashPolicy)
                }
            }
            if interface.mode == "active-backup", !interface.members.isEmpty {
                Field(title: "Carte préférée") {
                    PickerField(title: "Carte préférée", selection: $interface.primary, choices: [Choice("", "Aucune")] + interface.members.map { Choice($0, $0) }).frame(width: 220)
                }
            }
        case .vlan:
            // `eno1.10` says both by itself.
            if !name.contains(".") {
                HStack(alignment: .top, spacing: 16) {
                    Field(title: "Sur") { PickerField(title: "Sur", selection: $interface.parent, choices: [Choice("", "À choisir")] + network.interfaces.filter { $0.kind != .vlan }.map { Choice($0.name, $0.name) }) }
                    Field(title: "Numéro du VLAN") { NumberEntry(title: "Numéro du VLAN", value: $interface.tag, range: VLANList.numbers) }.frame(width: 150)
                }
            }
        case .card, .other: EmptyView()
        }
    }

    private func cards(_ selection: Binding<[String]>) -> some View {
        let choices = network.free(for: interface) + selection.wrappedValue.filter { !network.free(for: interface).contains($0) }
        return Group {
            if choices.isEmpty { Text("Toutes sont déjà prises").font(.text).foregroundStyle(Theme.secondary) } else { ToggleSet(choices: choices.map { Choice($0, $0) }, selection: selection) }
        }
    }

    private func address(_ title: String, _ version: IPVersion, _ address: Binding<String>, _ gateway: Binding<String>, _ example: String) -> some View {
        Field(title: title) {
            CheckedEntry(title: "Adresse \(title)", text: address, prompt: example, check: version.check(address: address.wrappedValue))
            CheckedEntry(title: "Passerelle \(title)", text: gateway, prompt: "Passerelle", check: version.check(host: gateway.wrappedValue))
        }
    }

    private var isNew: Bool { if case .new = subject { true } else { false } }
    private var network: HostNetwork { desk.network.value ?? HostNetwork(interfaces: [], pending: nil) }

    private var isReady: Bool {
        guard !isNew || InterfaceName.check(name, besides: network.names) == .valid else { return false }
        let checks = [IPVersion.four.check(address: interface.address), IPVersion.four.check(host: interface.gateway), IPVersion.six.check(address: interface.address6), IPVersion.six.check(host: interface.gateway6)]
        guard checks.allSatisfy(\.isAcceptable), VLANList.check(interface.vlans, in: .virtualMachine).isAcceptable else { return false }
        return switch interface.kind {
        case .bond: !interface.members.isEmpty
        case .vlan: name.contains(".") || !interface.parent.isEmpty && interface.tag != nil
        case .bridge, .card, .other: true
        }
    }

    private func send() {
        let (old, node) = (subject.interface, host.id)
        guard isNew else { return desk.ask { [interface] link throws(ProxmoxError) in try await link.change(old, to: interface, on: node) } }
        desk.ask { [new = interface.named(name)] link throws(ProxmoxError) in try await link.add(new, on: node) }
    }
}

extension HostInterface {
    /// The same under another name, before it is made.
    fileprivate func named(_ name: String) -> HostInterface {
        var new = HostInterface(kind, named: name)
        (new.startsWithHost, new.address, new.gateway, new.address6, new.gateway6, new.mtu, new.comment) = (startsWithHost, address, gateway, address6, gateway6, mtu, comment)
        (new.ports, new.isVLANAware, new.vlans, new.members, new.mode, new.hashPolicy, new.primary, new.parent, new.tag) = (ports, isVLANAware, vlans, members, mode, hashPolicy, primary, parent, tag)
        return new
    }
}
