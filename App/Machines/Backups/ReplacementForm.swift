import ProxmoxKit
import SwiftUI

/// What it takes to put a backup in the place of its machine: it has to be off, and somebody has to mean it.
struct ReplacementForm<Tuning: View>: View {
    let session: ServerSession
    let machine: Machine
    let file: MachineFile
    let backup: MachineFile.Backup
    @Binding var startsAfter: Bool
    @Binding var typedName: String
    /// What else can be changed on the way.
    @ViewBuilder let tuning: Tuning

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if file.isProtected, let snapshot = session.snapshot {
            ObstacleList(obstacles: [.isProtected], target: CommandTarget(session: session, snapshot: snapshot, machine: machine, file: file)) { dismiss() }
        } else {
            BeforeAfter(
                machineSymbol: machine.symbol, losses: losses,
                after: .init(symbol: "archivebox", title: backup.volume.createdAt?.precise ?? backup.volume.name, facts: facts)
            )
            VStack(spacing: 0) {
                PowerStep(session: session, machine: machine)
                AnswerRow(title: "Démarrer ensuite", symbol: "play") { Switch(title: "Démarrer ensuite", isOn: $startsAfter) }
            }
            tuning
            Field(title: "Écrivez «\u{00A0}\(machine.name)\u{00A0}» pour confirmer") {
                TextEntry(title: "Nom de la machine", text: $typedName)
            }
        }
    }

    private var losses: [String] {
        // They go with the disks.
        let snapshots = file.snapshots.value?.count ?? 0
        // The disks a virtual machine keeps out of its backups are only unplugged.
        let emptied = machine.kind == .container ? file.setup.value?.current.foldersLeftOut ?? [] : []
        return [
            backup.volume.createdAt.map { "\($0.age) de changements perdus" } ?? "Tout ce qu’elle contient est perdu",
            snapshots == 0 ? nil : snapshots == 1 ? "1 instantané perdu" : "\(snapshots) instantanés perdus",
        ].compactMap(\.self) + emptied.map { "\($0) vidé, absent des sauvegardes" }
    }

    private var facts: [String] {
        ["Disques et réglages", "\(Amount.text(backup.volume.size)) sur \(backup.storage.name)"]
    }
}

extension MachineFile {
    /// Proxmox does not replace a machine it must not delete.
    var isProtected: Bool { setup.value?.current[.isProtected] == true }
}

nonisolated extension Configuration {
    /// The folders on volumes that backups leave out. Restoring a container erases them all the same.
    ///
    /// Those of the host are neither saved nor touched.
    var foldersLeftOut: [String] {
        disks.compactMap { disk in
            guard case .folder(let path) = disk.use, disk.storage != nil, !self[.isBackedUp(disk.id)] else { return nil }
            return path
        }
    }
}

/// Turns the machine off without leaving the sheet.
private struct PowerStep: View {
    let session: ServerSession
    let machine: Machine

    /// The last attempt to turn it off, under way or failed.
    private var attempt: ServerSession.Job? {
        session.jobs[machine.id].flatMap { [.power(.shutdown), .power(.stop)].contains($0.action) ? $0 : nil }
    }

    /// Its system cannot hear that it has to stop.
    private var isPaused: Bool {
        if case .paused = machine.state { true } else { false }
    }

    var body: some View {
        if machine.load == nil, !session.isWorking(on: machine) {
            AnswerRow(title: "Machine éteinte", symbol: "power", tint: Theme.good) {
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.good)
                    .accessibilityHidden(true)
            }
        } else {
            AnswerRow(title: "Éteindre d’abord la machine", symbol: "power", tint: Theme.warning) {
                if session.isWorking(on: machine) {
                    Text(session.status(of: machine).text).font(.label).foregroundStyle(Theme.secondary)
                } else if !isPaused {
                    Button("Éteindre") { launch(.shutdown) }.buttonStyle(.secondary)
                }
                // Nothing of what it holds will be kept: when it does not listen, there is no reason to wait.
                if isPaused || attempt?.action == .power(.shutdown) {
                    Button("Forcer l’arrêt") { launch(.stop) }.buttonStyle(.secondary)
                }
            }
            if let failure = attempt?.failure { Explanation(text: failure).padding(.bottom, 8) }
        }
    }

    private func launch(_ action: PowerAction) {
        Task { await session.launch(.power(action), on: machine) }
    }
}
