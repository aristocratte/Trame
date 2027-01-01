import ProxmoxKit
import SwiftUI

/// Makes a machine of a backup: the one it was made from, as it was, or another one beside it.
struct RestoreSheet: View {
    let session: ServerSession
    let machine: Machine
    let file: MachineFile
    let backup: MachineFile.Backup

    @State private var makesAnother = false
    @State private var other = NewMachineDraft()
    @State private var typedName = ""
    @State private var startsAfter: Bool
    @State private var changes = RestoreChanges()
    /// The settings in the backup, once it has been opened.
    @State private var held: Configuration?
    @State private var pools: [ResourcePool] = []
    @Environment(Navigator.self) private var navigator

    init(session: ServerSession, machine: Machine, file: MachineFile, backup: MachineFile.Backup) {
        (self.session, self.machine, self.file, self.backup) = (session, machine, file, backup)
        _startsAfter = State(initialValue: machine.load != nil)
    }

    var body: some View {
        let disks = RestoredDisks(settings, on: session.snapshot?.diskStorages(for: machine) ?? [])
        SheetFrame(
            title: ["Restaurer la sauvegarde", backup.volume.createdAt.map { "du \($0.precise)" }].compactMap(\.self).joined(separator: " "),
            symbol: "archivebox", confirmation: makesAnother ? "Créer la machine" : "Remplacer la machine",
            isReady: target != nil && !(disks.areHomeless && changes.storage == nil), isDangerous: !makesAnother, confirm: restore
        ) {
            HStack(spacing: 10) {
                ChoiceCard(title: "Remplacer la machine", isSelected: !makesAnother) { makesAnother = false } picture: {
                    RestorePicture(symbol: machine.symbol, makesAnother: false)
                }
                ChoiceCard(title: "Créer une autre machine", isSelected: makesAnother) { makesAnother = true } picture: {
                    RestorePicture(symbol: machine.symbol, makesAnother: true)
                }
            }
            if makesAnother {
                NewMachineForm(draft: $other, others: machines, configuration: settings, kind: machine.kind)
                if disks.hasChoice { storageField(disks) }
                AdvancedFold { tuning(pools: pools) }
            } else {
                ReplacementForm(session: session, machine: machine, file: file, backup: backup, startsAfter: $startsAfter, typedName: $typedName) {
                    if disks.areHomeless { storageField(disks) }
                    AdvancedFold {
                        if disks.hasChoice, !disks.areHomeless { storageField(disks) }
                        tuning()
                    }
                }
            }
        }
        .onChange(of: disks.areHomeless, initial: true) { _, areHomeless in
            if areHomeless, changes.storage == nil { changes.storage = disks.roomiest?.name }
        }
        .task {
            other.name = machine.nameOfCopy(beside: machines)
            if let next = try? await session.link.nextMachineID(), other.number.isEmpty { other.number = String(next) }
            pools = await session.pools()
        }
        .task {
            // Some are locked with a key nobody gave: the machine as it is then says enough.
            if let text = try? await session.link.configuration(in: backup.volume.id, on: backup.storage.node) { held = Configuration(file: text) }
        }
    }

    private func storageField(_ disks: RestoredDisks) -> some View {
        Field(title: "Stockage") {
            StorageChoice(
                storages: disks.storages, original: disks.areHomeless ? [] : disks.origins, size: disks.size, selection: $changes.storage
            )
        }
    }

    private func tuning(pools: [ResourcePool] = []) -> some View {
        RestoreTuning(changes: $changes, kind: machine.kind, held: settings, isLive: backup.volume.canRunMeanwhile, pools: pools)
    }

    private var machines: [Machine] { session.snapshot?.machines ?? [] }
    private var settings: Configuration? { held ?? file.setup.value?.current }

    /// `nil` as long as Proxmox would say no, or as nobody has really meant it.
    private var target: RestoreTarget? {
        if makesAnother { return other.target(beside: machines) }
        let isOff = machine.load == nil && !session.isWorking(on: machine)
        return isOff && !file.isProtected && typedName == machine.name ? .sameMachine : nil
    }

    private func restore() {
        guard let target else { return }
        var changes = changes
        if makesAnother { changes.name = other.name.isEmpty ? nil : other.name } else { changes.pool = nil }
        let (job, navigator) = (MachineJob.restoring(backup.volume.id, to: target, with: changes), navigator)
        Task {
            // One that starts meanwhile is on already.
            switch target {
            case .sameMachine: await session.launch(job, on: machine, thenStarts: startsAfter && !changes.startsMeanwhile)
            case .newMachine: await session.launch(job, on: machine, followedBy: navigator, thenStarts: other.startsAfter && !changes.startsMeanwhile)
            }
        }
    }
}

nonisolated extension Volume {
    /// Whether a machine can run on it while it is copied: Proxmox only does that with a virtual machine on a Proxmox Backup Server.
    var canRunMeanwhile: Bool { kind == .backup && id.contains(":backup/vm/") }
}

extension ServerSession {
    /// For a job that makes another machine. The window goes to that one as soon as it is there, and comes back if it could not be made.
    func launch(_ job: MachineJob, on machine: Machine, followedBy navigator: Navigator, thenStarts: Bool) async {
        let (made, tab) = (job.busyMachine(on: machine.id), navigator.tab)
        /// Unless somebody has gone elsewhere in the meantime.
        func go(from old: Machine.ID, to new: Machine.ID, tab: MachineTab, on task: TaskID? = nil) {
            guard navigator.place == Place(server: id, subject: .machine(old)) else { return }
            navigator.open(.machine(new), tab: tab, on: task)
        }
        await launch(job, on: machine) { go(from: machine.id, to: made, tab: .tasks, on: $0) }
        guard let new = snapshot?.machine(made) else { return go(from: made, to: machine.id, tab: tab) }
        if thenStarts, jobs[made]?.failure == nil { await launch(.power(.start), on: new) }
    }
}
