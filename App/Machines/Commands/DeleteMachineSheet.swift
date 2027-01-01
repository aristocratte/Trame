import ProxmoxKit
import SwiftUI

struct DeleteMachineSheet: View {
    let target: CommandTarget
    let done: () -> Void

    @State private var typedName = ""
    @State private var forgets = false
    @State private var destroysStrays = false
    /// Disks that carry its number and that its configuration does not know. `nil` until every storage has answered.
    @State private var strays: [Volume]?
    @FocusState private var isNaming: Bool

    var body: some View {
        let obstacles = target.obstacles(before: .delete)
        SheetFrame(
            title: "Supprimer \(target.machine.name)", symbol: MachineCommand.delete.symbol, confirmation: "Supprimer",
            isReady: obstacles.isEmpty && typedName == target.machine.name && target.situation.allows(.delete), isDangerous: true
        ) {
            target.launch(.delete(forgets: forgets, destroysUnlistedDisks: destroysStrays))
            done()
        } content: {
            if obstacles.isEmpty { form } else { ObstacleList(obstacles: obstacles, target: target, leave: done) }
        }
        .task { strays = await findStrays() }
    }

    @ViewBuilder private var form: some View {
        HStack(spacing: 10) {
            if !disks.isEmpty {
                Fate(symbol: "internaldrive", title: disks.count == 1 ? "1 disque" : "\(disks.count) disques", detail: "\(size) effacés", isLost: true)
            }
            if let count = target.file.snapshots.value?.count, count > 0 {
                Fate(symbol: "camera", title: count == 1 ? "1 instantané" : "\(count) instantanés", detail: count == 1 ? "Effacé" : "Effacés", isLost: true)
            }
            if let backups = target.file.backups.value, !backups.isEmpty {
                Fate(
                    symbol: "archivebox", title: backups.count == 1 ? "1 sauvegarde" : "\(backups.count) sauvegardes",
                    detail: "\(backups.count == 1 ? "Gardée" : "Gardées") sur \(Set(backups.map(\.storage.name)).sorted().joined(separator: ", "))", isLost: false
                )
            }
        }
        VStack(spacing: 2) {
            SwitchLine(
                symbol: "calendar.badge.minus", title: "La retirer aussi des tâches planifiées", isOn: $forgets,
                help: "Sauvegardes planifiées, réplication et haute disponibilité (purge)."
            )
            SwitchLine(
                symbol: "externaldrive.badge.questionmark", title: "Effacer aussi ses disques orphelins", detail: strayAmount, isOn: $destroysStrays,
                help: "Ceux qui portent son numéro sans être dans sa configuration (destroy-unreferenced-disks)."
            )
            .disabled(strays?.isEmpty == true)
        }
        Field(title: "Écrivez «\u{00A0}\(target.machine.name)\u{00A0}» pour confirmer") {
            TextEntry(title: "Nom de la machine", text: $typedName)
                .focused($isNaming)
                .task {
                    // When it comes late, once the machine has been turned off from here, the sheet has to make room for it first.
                    try? await Task.sleep(for: .milliseconds(100))
                    isNaming = true
                }
        }
    }

    private var disks: [Disk] { target.file.configuration.ownDisks }
    private var size: String { Amount.text(disks.compactMap(\.size).reduce(0, +)) }

    private var strayAmount: String? {
        strays.map { $0.isEmpty ? "Aucun" : Amount.text($0.map(\.size).reduce(0, +)) }
    }

    private func findStrays() async -> [Volume]? {
        let machine = target.machine
        // By name: a disk that hangs on a template has a longer path in a configuration than on its storage.
        let known = Set(target.file.configuration.disks.map { $0.volume.split { ":/".contains($0) }.last.map(String.init) ?? "" })
        var found: [Volume] = []
        for storage in target.snapshot.storages where storage.usage != nil && (storage.isShared || storage.node == machine.node) {
            guard let volumes = try? await target.session.link.volumes(on: storage) else { return nil }
            found += volumes.filter { volume in
                // The memory kept by a snapshot goes away with it.
                volume.machine == machine.id && [.virtualMachineDisk, .containerDisk].contains(volume.kind)
                    && !known.contains(volume.name) && !volume.name.contains("-state-")
            }
        }
        return found
    }
}

/// What becomes of something that belongs to the machine.
private struct Fate: View {
    let symbol: String
    let title: String
    let detail: String
    let isLost: Bool

    var body: some View {
        HStack(spacing: 10) {
            IconTile(symbol: symbol, tint: isLost ? Theme.danger : Theme.good)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.label)
                    .foregroundStyle(Theme.ink)
                Text(detail)
                    .font(.small)
                    .foregroundStyle(Theme.secondary)
            }
            .monospacedDigit()
            .lineLimit(1)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.control, in: .rect(cornerRadius: Radius.tile))
    }
}

/// Like the switches of a machine's settings, for something that is not one.
private struct SwitchLine: View {
    let symbol: String
    let title: String
    var detail: String?
    @Binding var isOn: Bool
    let help: String

    var body: some View {
        HStack(spacing: 12) {
            IconTile(symbol: symbol, side: 30)
            Text(title)
                .font(.label)
                .foregroundStyle(Theme.ink)
            Spacer(minLength: 12)
            if let detail {
                Text(detail)
                    .font(.text)
                    .monospacedDigit()
                    .foregroundStyle(Theme.secondary)
            }
            Switch(title: title, isOn: $isOn)
        }
        .lineLimit(1)
        .frame(minHeight: 44)
        .help(help)
    }
}
