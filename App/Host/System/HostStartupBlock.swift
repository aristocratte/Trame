import ProxmoxKit
import SwiftUI

/// What a host does as it starts, and when it takes memory back from its machines.
struct HostStartupBlock: View {
    let host: Host
    @State private var desk: SystemDesk<HostStartup>
    @State private var edited: Edited<HostStartup>?

    init(host: Host) {
        self.host = host
        _desk = State(initialValue: SystemDesk(host) { link, node throws(ProxmoxError) in try await link.startup(of: node) })
    }

    /// Another host sends the call: one alone cannot be woken this way.
    private var canBeWoken: Bool { host.snapshot.nodes.count > 1 }

    var body: some View {
        DeskBlock(title: "Démarrage", desk: desk) { startup in
            OptionGrid(minimum: 280) {
                FactRow(title: "Machines", symbol: "hourglass") { Text(startup.delay == .zero ? "Dès que le serveur est prêt" : "\(startup.delay.coarse) après le serveur") }
                FactRow(title: "Mémoire", symbol: "memorychip") { Text("Reprise dès \(startup.memoryTarget)\u{00A0}%") }.help("Au-delà, les VM dont la mémoire est ajustable en rendent")
                if canBeWoken || !startup.wakeAddress.isEmpty { FactRow(title: "Réveil", symbol: "sunrise") { Text(startup.wakeAddress.isEmpty ? "Impossible à distance" : startup.wakeAddress) } }
            }
        } actions: { startup in
            Button("Modifier") { edited = Edited(startup) }.buttonStyle(.secondary)
        }
        .sheet(item: $edited) { HostStartupSheet(startup: $0.value, canBeWoken: canBeWoken, save: save) }
    }

    private func save(_ startup: HostStartup) {
        desk.ask(correct: { edited = Edited(startup) }) { link, node throws(ProxmoxError) in try await link.set(startup, of: node) }
    }
}

private struct HostStartupSheet: View {
    @State var startup: HostStartup
    let canBeWoken: Bool
    let save: (HostStartup) -> Void

    var body: some View {
        SheetFrame(title: "Démarrage", symbol: "power", confirmation: "Enregistrer", isReady: isReady) {
            startup.wakeAddress = HardwareAddress.tidy(startup.wakeAddress)
            save(startup)
        } content: {
            AnswerRow(title: "Attendre avant de démarrer les machines", symbol: "hourglass") {
                NumberEntry(title: "Attendre avant de démarrer les machines", value: Binding { Int(startup.delay.components.seconds) } set: { startup.delay = .seconds($0) }, unit: "s", range: 0...300).frame(width: 118)
            }
            AnswerRow(title: "Reprendre de la mémoire aux VM à partir de", symbol: "memorychip") {
                NumberEntry(title: "Reprendre de la mémoire aux VM à partir de", value: $startup.memoryTarget, unit: "%", range: 0...100).frame(width: 118)
            }
            if canBeWoken { wake } else { AdvancedFold { wake } }
        }
    }

    @ViewBuilder private var wake: some View {
        Field(title: "Réveil par le réseau\u{00A0}: adresse MAC de sa carte") {
            CheckedEntry(title: "Adresse MAC", text: $startup.wakeAddress, prompt: "Aucun réveil", check: HardwareAddress.check(startup.wakeAddress))
        }
        .help("Wake-on-LAN")
        if !startup.wakeAddress.isEmpty {
            HStack(alignment: .top, spacing: 16) {
                Field(title: "Envoyé par") { TextEntry(title: "Envoyé par", text: $startup.wakeInterface, prompt: "La sortie habituelle") }
                Field(title: "Envoyé à") { CheckedEntry(title: "Envoyé à", text: $startup.wakeBroadcast, prompt: "255.255.255.255", check: IPVersion.four.check(host: startup.wakeBroadcast)) }
            }
        }
    }

    private var isReady: Bool { HardwareAddress.check(startup.wakeAddress).isAcceptable && (startup.wakeAddress.isEmpty || IPVersion.four.check(host: startup.wakeBroadcast).isAcceptable) }
}
