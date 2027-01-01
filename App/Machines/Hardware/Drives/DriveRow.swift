import ProxmoxKit
import SwiftUI

/// One disk or drive of a machine.
struct DriveRow: View {
    let machine: Machine
    let file: MachineFile
    let disk: Disk
    let situation: DiskSituation
    let open: (DriveSheet) -> Void

    @State private var isAskingToDestroy = false

    /// So that sizes stand under one another, whatever can be done to each disk.
    private static let commandsWidth = 164.0

    var body: some View {
        let identity = DriveIdentity(disk, in: file.inventory.everything)
        PartRow(file: file, option: disk.id, symbol: identity.symbol, title: identity.title, details: identity.facts, farewell: farewell, isLossy: disk.use == .unused) {
            size
        } actions: {
            HStack(spacing: 8) {
                if file.inventory.presence(of: disk.id) == .planned { plannedCommands } else { commands }
            }
            .frame(width: Self.commandsWidth, alignment: .trailing)
        }
        .popover(isPresented: $isAskingToDestroy, arrowEdge: .bottom) {
            Confirmation(question: "Détruire \(disk.volume.fileName)\u{00A0}?", consequence: "Tout ce qu’il contient sera perdu pour de bon une fois les modifications appliquées.", confirmation: "Détruire") {
                withAnimation(Motion.state) { file[disk.id] = nil }
            }
        }
    }

    @ViewBuilder private var size: some View {
        if let total = disk.shownSize {
            HStack(spacing: 14) {
                // Only a container says how full its system disk is.
                if disk.id == "rootfs", let used = machine.load?.disk {
                    Ticks(share: Usage(used: used, total: total).fraction, color: Metric.disk.color).frame(width: 112)
                    Text(Amount.text(used, of: total))
                } else {
                    Text(Amount.text(total))
                }
            }
            .font(.label)
            .monospacedDigit()
            .foregroundStyle(Theme.ink)
            .lineLimit(1)
            .fixedSize()
        }
    }

    /// Nothing has been made yet: it can be set up again, or forgotten.
    @ViewBuilder private var plannedCommands: some View {
        switch disk.use {
        case .data, .folder: IconButton(symbol: "slider.horizontal.3", title: "Modifier") { open(.options(disk.id)) }
        case .media where DiscContent(disk) != .cloudInit: IconButton(symbol: "slider.horizontal.3", title: "Modifier") { open(.disc(disk.id)) }
        case .media, .firmware, .trustedModule, .unused: EmptyView()
        }
        IconButton(symbol: "xmark", title: "Ne pas ajouter") { withAnimation(Motion.state) { file[disk.id] = nil } }
    }

    @ViewBuilder private var commands: some View {
        switch disk.use {
        case .data, .folder:
            if disk.canGrow {
                let obstacle = situation.obstacle(to: .grow, on: disk)
                Button("Agrandir") { open(.grow(disk.id)) }
                    .buttonStyle(.secondary)
                    .disabled(obstacle != nil)
                    .help(obstacle ?? "")
            }
            IconButton(symbol: "slider.horizontal.3", title: "Options") { open(.options(disk.id)) }
        case .media where DiscContent(disk) != .cloudInit:
            Button("Changer") { open(.disc(disk.id)) }.buttonStyle(.secondary)
        case .unused:
            Button("Rebrancher") { open(.plugBack(disk.id)) }.buttonStyle(.secondary)
        case .media, .firmware, .trustedModule: EmptyView()
        }
        if DiskCommand.allCases.contains(where: { $0 != .grow && DiskSituation.isOffered($0, for: disk) }) {
            IconMenu(title: "Autres actions") { menu }
        }
    }

    @ViewBuilder private var menu: some View {
        if disk.use == .media, disk.volume != "none", !disk.isCloudInit {
            Button("Éjecter", systemImage: "eject") { withAnimation(Motion.state) { file.eject(disk.id) } }
        }
        command(.move, disk.format == nil ? "Déplacer vers un autre stockage…" : "Déplacer ou convertir…", "arrow.right.circle") { open(.move(disk.id)) }
        command(.give, "Transférer à une autre machine…", "arrow.left.arrow.right") { open(.give(disk.id)) }
        command(.unplug, isKeptWhenUnplugged ? "Débrancher" : "Retirer", "minus.circle") { withAnimation(Motion.state) { file[disk.id] = nil } }
        command(.destroy, "Détruire…", "trash") { isAskingToDestroy = true }
    }

    @ViewBuilder private func command(_ command: DiskCommand, _ title: String, _ symbol: String, perform: @escaping () -> Void) -> some View {
        if DiskSituation.isOffered(command, for: disk) {
            CommandItem(title: title, symbol: symbol, obstacle: situation.obstacle(to: command, on: disk), perform: perform)
        }
    }

    /// The volume of a disk stays on its storage. That of cloud-init goes with it, and a folder or an image was never the machine's.
    private var isKeptWhenUnplugged: Bool { disk.storage != nil && disk.use != .media }

    private var farewell: String {
        disk.use == .unused ? "Sera détruit" : isKeptWhenUnplugged ? "Sera débranché" : "Sera retiré"
    }
}
