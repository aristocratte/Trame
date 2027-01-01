import ProxmoxKit
import SwiftUI

/// What a host is called, and whom it asks for the names of the others.
struct NamesBlock: View {
    let host: Host
    @State private var desk: SystemDesk<NameServers>
    @State private var edited: Edited<NameServers>?

    init(host: Host) {
        self.host = host
        _desk = State(initialValue: SystemDesk(host) { link, node throws(ProxmoxError) in try await link.nameServers(of: node) })
    }

    var body: some View {
        DeskBlock(title: "Noms", desk: desk) { servers in
            OptionGrid(minimum: 280) {
                FactRow(title: "Nom", symbol: "server.rack") { Text(host.id) }
                FactRow(title: "Domaine", symbol: "globe") { Text(servers.domain.isEmpty ? "Aucun" : servers.domain) }
                FactRow(title: "DNS", symbol: "magnifyingglass") { Text(servers.addresses.isEmpty ? "Aucun" : servers.addresses.joined(separator: ", ")) }
                if servers.belongToTailscale { FactRow(title: "Tenus par", symbol: "network") { Text("Tailscale") }.help("Tailscale écrit lui-même ces réglages, et remettrait les siens") }
            }
        } actions: { servers in
            Button("Modifier") { edited = Edited(servers) }.buttonStyle(.secondary)
        }
        .sheet(item: $edited) { edited in
            NameServersSheet(servers: edited.value) { typed in
                desk.ask(correct: { self.edited = Edited(typed) }) { link, node throws(ProxmoxError) in try await link.set(typed, of: node) }
            }
        }
    }
}

/// The DNS servers, in the order they are asked.
private struct NameServersSheet: View {
    let save: (NameServers) -> Void
    private let belongedToTailscale: Bool
    @State private var domain: String
    @State private var addresses: [String]

    init(servers: NameServers, save: @escaping (NameServers) -> Void) {
        (self.save, belongedToTailscale) = (save, servers.belongToTailscale)
        _domain = State(initialValue: servers.domain)
        // Proxmox has room for three.
        _addresses = State(initialValue: Array((servers.addresses + ["", "", ""]).prefix(3)))
    }

    var body: some View {
        SheetFrame(title: "DNS et domaine", symbol: "magnifyingglass", confirmation: "Enregistrer", isReady: isReady, width: 480) {
            save(NameServers(addresses: addresses.filter { !$0.isEmpty }, domain: domain))
        } content: {
            if belongedToTailscale { Consequence(text: "Tailscale écrit lui-même ces réglages\u{00A0}: il remettra sans doute les siens.") }
            Field(title: "Serveurs DNS, dans l’ordre") {
                VStack(spacing: 8) {
                    ForEach(addresses.indices, id: \.self) { index in
                        CheckedEntry(title: "Serveur DNS \(index + 1)", text: $addresses[index], prompt: ["1.1.1.1", "9.9.9.9", "En secours"][index], check: SystemChecks.nameServer(addresses[index]))
                    }
                }
            }
            Field(title: "Domaine") { CheckedEntry(title: "Domaine", text: $domain, prompt: "lan", check: SystemChecks.domain(domain)) }
                .help("Ajouté aux noms sans point\u{00A0}: nas devient nas.lan")
        }
    }

    private var isReady: Bool { addresses.contains { !$0.isEmpty } && addresses.allSatisfy { SystemChecks.nameServer($0).isAcceptable } && SystemChecks.domain(domain).isAcceptable }
}
