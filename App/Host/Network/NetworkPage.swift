import ProxmoxKit
import SwiftUI

/// The network of a host: each bridge with the card that leads out of it, and the machines plugged into it.
struct NetworkPage: View {
    let host: Host

    @State private var desk: NetworkDesk
    @State private var sheet: InterfaceSheet.Subject?
    @Environment(Navigator.self) private var navigator

    init(host: Host) {
        self.host = host
        _desk = State(initialValue: NetworkDesk(host.session, node: host.id))
    }

    var body: some View {
        HostFrame(section: .network, host: host) {
            if let network = desk.network.value {
                AddMenu {
                    CommandItem(title: "Pont…", symbol: "point.3.connected.trianglepath.dotted") { sheet = .new(HostInterface(.bridge, named: network.freeName("vmbr"))) }
                    CommandItem(title: "Agrégat de cartes…", symbol: "link") { sheet = .new(HostInterface(.bond, named: network.freeName("bond"))) }
                    CommandItem(title: "VLAN…", symbol: "tag") { sheet = .new(HostInterface(.vlan, named: "")) }
                }
            }
        } blocks: {
            if let refusal = desk.refusal { RefusalNotice(reason: refusal) { desk.refusal = nil } }
            ReadingView(reading: desk.network) { network in
                ForEach(network.interfaces.filter { $0.kind == .bridge }) { bridge($0, in: network) }
                others(in: network)
            }
        }
        .overlay(alignment: .bottom) { if let network = desk.network.value, network.pending != nil || desk.isApplying { PendingNetworkBar(desk: desk, host: host, network: network) } }
        .animation(Motion.layout, value: desk.network.value?.pending)
        .sheet(item: $sheet) { InterfaceSheet(host: host, desk: desk, subject: $0) }
        .task { await desk.load() }
    }

    private func bridge(_ bridge: HostInterface, in network: HostNetwork) -> some View {
        let guests = desk.guests[bridge.name] ?? []
        return Block(title: bridge.name, detail: ([bridge.comment] + bridge.addresses).filter { !$0.isEmpty }.joined(separator: "   ")) {
            VStack(spacing: 2) {
                if bridge.ports.isEmpty {
                    ListRow(symbol: "house", title: "Aucune carte", detail: "Un réseau entre ses machines seulement") { EmptyView() }
                }
                ForEach(bridge.ports, id: \.self) { name in
                    let port = network.interfaces.first { $0.name == name }
                    ListRow(
                        symbol: port?.symbol ?? "cable.connector", tint: port?.isActive == true ? Theme.good : nil, title: name,
                        detail: [port?.nature ?? "Absente", port?.comment, bridge.gateway.isEmpty ? nil : "vers \(bridge.gateway)"].compactMap(\.self).filter { !$0.isEmpty }.joined(separator: "   ")
                    ) {
                        if let port { edit(port) }
                    }
                }
                ForEach(guests) { guest in
                    ListRow(symbol: guest.machine.symbol, tint: host.session.tint(of: guest.machine), title: guest.machine.name, detail: detail(of: guest)) {
                        Button("Ouvrir") { navigator.open(.machine(guest.machine.id), tab: .hardware) }.buttonStyle(.secondary)
                    }
                }
            }
        } actions: {
            if bridge.isVLANAware { Text("VLAN").font(.small).foregroundStyle(Theme.secondary).help("Chaque machine peut y être sur un VLAN à elle") }
            edit(bridge)
        }
    }

    private func detail(of guest: NetworkDesk.Guest) -> String {
        let address = guest.card.assignedAddress.flatMap { $0 == "dhcp" ? nil : $0 } ?? host.session.addresses[guest.machine.id]?.first
        return [guest.card.id, address, guest.card.vlan.map { "VLAN \($0)" }, guest.card.isUnplugged ? "débranchée" : nil].compactMap(\.self).joined(separator: "   ")
    }

    /// Those that no bridge holds.
    @ViewBuilder private func others(in network: HostNetwork) -> some View {
        let held = Set(network.interfaces.filter { $0.kind == .bridge }.flatMap(\.ports))
        let others = network.interfaces.filter { $0.kind != .bridge && !held.contains($0.name) }
        if !others.isEmpty {
            Block(title: "Autres interfaces", detail: String(others.count)) {
                VStack(spacing: 2) {
                    ForEach(others) { interface in
                        let facts = [interface.nature] + interface.addresses + [interface.members.joined(separator: ", "), interface.comment]
                        ListRow(symbol: interface.symbol, tint: interface.isActive ? Theme.good : nil, title: interface.name, detail: facts.filter { !$0.isEmpty }.joined(separator: "   ")) { edit(interface) }
                    }
                }
            }
        }
    }

    @ViewBuilder private func edit(_ interface: HostInterface) -> some View {
        if case .other = interface.kind { EmptyView() } else {
            IconButton(symbol: "slider.horizontal.3", title: "Modifier \(interface.name)") { sheet = .change(interface) }
        }
    }
}

/// What is written and not in use yet. It floats above the page until that is settled.
private struct PendingNetworkBar: View {
    let desk: NetworkDesk
    let host: Host
    let network: HostNetwork
    @State private var showsDifference = false

    var body: some View {
        FloatingBar {
            Circle().fill(Theme.accent).frame(width: 7, height: 7)
            Text(desk.isApplying ? "Application du réseau…" : "Réseau modifié, pas encore appliqué")
            if let pending = network.pending {
                Button("Voir") { showsDifference = true }
                    .buttonStyle(.quiet)
                    .popover(isPresented: $showsDifference, arrowEdge: .top) {
                        ScrollView { Text(pending).font(.code).textSelection(.enabled).padding(16).frame(maxWidth: .infinity, alignment: .leading) }.frame(width: 460, height: 320).background(Theme.page).lineLimit(nil)
                    }
            }
            Color.clear.frame(width: 24, height: 1)
            Button("Abandonner") { desk.ask { [node = host.id] link throws(ProxmoxError) in try await link.revertNetwork(of: node) } }.buttonStyle(.quiet)
            ConfirmButton(question: "Appliquer le nouveau réseau \(host.id.withDe)\u{00A0}?", consequence: consequence, confirmation: "Appliquer") { desk.apply() } label: { Text("Appliquer") }
                .buttonStyle(.primary)
        }
        .disabled(desk.isApplying)
    }

    private var consequence: String {
        let names = Set(desk.guests.values.flatMap(\.self).filter { $0.machine.load != nil }.map(\.machine.name)).sorted()
        return (names.isEmpty ? "" : "\(names.joined(separator: ", "))\u{00A0}: leur réseau peut se couper un instant. ")
            + "Si le serveur ne répond plus ensuite, il faudra un écran et un clavier branchés dessus pour revenir en arrière."
    }
}
