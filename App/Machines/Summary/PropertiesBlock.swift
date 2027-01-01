import ProxmoxKit
import SwiftUI

/// What the machine is. Each line leads to where it is set.
struct PropertiesBlock: View {
    let session: ServerSession
    let machine: Machine
    let file: MachineFile
    let inside: Inside

    @Environment(Navigator.self) private var navigator
    @Environment(Spotlight.self) private var spotlight

    var body: some View {
        Block(title: "Propriétés") {
            VStack(alignment: .leading, spacing: 0) {
                if case .failed(let reason) = file.setup {
                    Explanation(text: reason).padding(.bottom, 10)
                } else {
                    setup
                }
                backup
                PoolProperty(session: session, machine: machine)
                if let date = configuration.birth {
                    PropertyRow(title: "Création", symbol: "calendar") { Text(date.formatted(.dateTime.day().month().year().locale(.french))) }
                }
                PropertyRow(title: "Identifiant", symbol: "number", open: { navigator.open(.server) }) {
                    // A number, but not one to be read with a separator.
                    Text(verbatim: "\(machine.id) sur \(machine.node)")
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }

    private var configuration: Configuration { file.configuration }

    @ViewBuilder private var setup: some View {
        let cards = configuration.networkCards(in: machine.kind)
        let disks = configuration.dataDisks
        let isRead = file.setup.value != nil
        PropertyRow(title: "Adresse", symbol: "mappin.circle", open: { showAddress(cards) }) { address(cards) }
        PropertyRow(title: "Système", symbol: "macwindow", options: ["ostype"], open: { show(.options, Setting.system.id) }) {
            // Nobody says `GNU/Linux`.
            Text(inside.report?.system?.replacing("GNU/Linux ", with: "") ?? configuration.systemName ?? "")
                .help(inside.report?.kernel.map { "Noyau \($0)" } ?? "")
        }
        PropertyRow(
            title: "Processeur", symbol: Metric.processor.symbol, options: ["cores", "sockets", "cpu", "cpulimit"], open: { show(.hardware, ProcessorBlock.self) }
        ) {
            Text(isRead ? configuration.processorWords(for: machine.kind) : "")
        }
        PropertyRow(
            title: "Mémoire", symbol: Metric.memory.symbol, options: ["memory", "swap", "balloon"], open: { show(.hardware, MemoryBlock.self) }
        ) {
            Text(isRead ? configuration.memoryWords(for: machine.kind, swap: inside.report?.swap) : "")
        }
        PropertyRow(
            title: disks.count > 1 ? "Disques" : "Disque", symbol: Metric.disk.symbol, options: disks.map(\.id),
            open: { show(.hardware, DrivesBlock.self) }
        ) { Text(isRead ? configuration.diskWords : "") }
        PropertyRow(
            title: "Réseau", symbol: Metric.network.symbol, options: cards.map(\.id), open: { show(.hardware, CardsBlock.self) }
        ) {
            VStack(alignment: .leading, spacing: 5) {
                if isRead, cards.isEmpty { Text("Aucune carte") }
                ForEach(cards) { Text($0.words) }
            }
        }
        PropertyRow(title: "Démarrage", symbol: "power", options: ["onboot"], open: { show(.options, Setting<Bool>.startsAtBoot.id) }) {
            Text(!isRead ? "" : configuration[.startsAtBoot] ? "Avec le serveur" : "À la main")
        }
        PropertyRow(title: "Protection", symbol: "lock", options: ["protection"], open: { show(.options, Setting<Bool>.isProtected.id) }) {
            Text(!isRead ? "" : configuration[.isProtected] ? "Suppression bloquée" : "Aucune")
        }
        if machine.kind == .virtualMachine {
            PropertyRow(title: "Agent invité", symbol: "puzzlepiece.extension", options: ["agent"], open: { show(.options, Setting<Bool>.usesGuestAgent.id) }) {
                if inside == .silent {
                    Text("Ne répond pas").foregroundStyle(Theme.warning).help("qemu-guest-agent doit être installé et lancé dans la machine")
                } else {
                    Text(!isRead ? "" : configuration[.usesGuestAgent] ? "Activé" : "Désactivé")
                }
            }
        }
        if let sessions = inside.report?.sessions, !sessions.isEmpty {
            PropertyRow(title: sessions.count > 1 ? "Connectés" : "Connecté", symbol: "person") {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(sessions) { Text("\($0.user), depuis \($0.since.age)") }
                }
            }
        }
    }

    @ViewBuilder private func address(_ cards: [NetworkCard]) -> some View {
        let known = session.addresses[machine.id] ?? []
        // What a machine that is off will answer to, when that is written down.
        let written = cards.compactMap(\.assignedAddress).filter { $0 != "dhcp" }.map { String($0.prefix { $0 != "/" }) }
        let shown = known.isEmpty ? written : known
        if !shown.isEmpty {
            VStack(alignment: .leading, spacing: 5) {
                ForEach(shown, id: \.self) { CopyButton(text: $0) }
            }
            .lineLimit(1)
            .truncationMode(.middle)
        } else if file.setup.value != nil, session.addresses[machine.id] != nil {
            let isAsleep = machine.load == nil && cards.contains { $0.assignedAddress == "dhcp" }
            Text(isAsleep ? "Par DHCP" : "Inconnue")
                .foregroundStyle(Theme.secondary)
                .help(needsAgent ? "Seul l’agent invité peut la donner" : "")
        } else {
            Text("")
        }
    }

    /// Nobody but the agent inside knows the address of a virtual machine.
    private var needsAgent: Bool {
        machine.kind == .virtualMachine && machine.load != nil && session.addresses[machine.id]?.isEmpty == true
    }

    /// It is set with the card, unless cloud-init gives it.
    private func showAddress(_ cards: [NetworkCard]) {
        if needsAgent {
            show(.options, Setting<Bool>.usesGuestAgent.id)
        } else if let card = cards.first, configuration.disks.contains(where: \.isCloudInit) {
            show(.options, Setting.address(of: card.id, in: machine.kind).id)
        } else {
            show(.hardware, CardsBlock.self)
        }
    }

    private var backup: some View {
        PropertyRow(title: "Sauvegarde", symbol: "archivebox", open: { show(.backups) }) {
            switch file.backups {
            case .pending: Text("")
            case .failed: Text("Inconnue").foregroundStyle(Theme.secondary)
            case .ready(let backups):
                if let date = backups.first?.volume.createdAt { Text("\(date.brief), \(date.ago)") } else { Text("Aucune").foregroundStyle(Theme.warning) }
            }
        }
    }

    private func show(_ tab: MachineTab, _ entry: OptionEntry.ID? = nil) {
        if let entry { navigator.show(entry, of: machine.id, on: tab, under: spotlight) } else { navigator.open(.machine(machine.id), tab: tab) }
    }

    /// What a block is about before anything else is its first entry.
    private func show(_ tab: MachineTab, _ block: any OptionHolder.Type) {
        show(tab, block.entries(for: machine.kind).first?.id)
    }
}
