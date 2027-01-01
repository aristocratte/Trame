import ProxmoxKit
import SwiftUI

struct CloneMachineSheet: View {
    let target: CommandTarget
    let done: () -> Void
    @State private var draft: CloneDraft
    @State private var pools: [ResourcePool] = []

    init(target: CommandTarget, done: @escaping () -> Void) {
        (self.target, self.done) = (target, done)
        _draft = State(initialValue: CloneDraft(of: target.machine, beside: target.snapshot.machines))
    }

    var body: some View {
        let obstacles = target.obstacles(before: .clone)
        SheetFrame(
            title: "Cloner \(target.machine.name)", symbol: MachineCommand.clone.symbol, confirmation: "Cloner",
            isReady: options != nil && obstacles.isEmpty && (presentCanBeCopied || draft.snapshot != nil)
        ) {
            // Read now: Return runs this closure as it was when the sheet opened.
            guard let options else { return }
            target.launch(.clone(options))
            done()
        } content: {
            if obstacles.isEmpty { form } else { ObstacleList(obstacles: obstacles, target: target, leave: done) }
        }
        // They may still be on their way when the sheet opens.
        .onChange(of: snapshots.first?.id, initial: true) { _, latest in
            if !presentCanBeCopied, draft.snapshot == nil { draft.snapshot = latest }
        }
        .task {
            let next = try? await target.session.link.nextMachineID()
            if let next, draft.number.isEmpty { draft.number = String(next) }
            pools = await target.session.pools()
        }
    }

    private var options: CloneOptions? { draft.options(beside: target.snapshot.machines) }

    @ViewBuilder private var form: some View {
        HStack(alignment: .top, spacing: 12) {
            Field(title: "Nom") {
                CheckedEntry(title: "Nom", text: $draft.name, check: TypingCheck(flaw: draft.nameFlaw))
            }
            Field(title: "Numéro") {
                CheckedEntry(title: "Numéro", text: $draft.number, check: TypingCheck(flaw: draft.number.isEmpty ? nil : draft.numberFlaw(beside: target.snapshot.machines)))
            }
            .frame(width: 164)
        }
        if target.machine.state == .template {
            Field(title: "Copie") {
                ChoiceGrid(minimum: 200) {
                    ChoiceCard(title: "Liée au modèle", detail: "Ne garde que ses différences", isSelected: !draft.isFull) { draft.isFull = false } picture: {
                        CopyPicture(isFull: false)
                    }
                    ChoiceCard(title: "Complète", detail: "Vit sans le modèle", isSelected: draft.isFull) { draft.isFull = true } picture: {
                        CopyPicture(isFull: true)
                    }
                }
            }
        }
        if !snapshots.isEmpty {
            Field(title: "À partir de") { moments }
        }
        if nodes.count > 1 {
            Field(title: "Serveur") {
                PickerField(
                    title: "Serveur", selection: Binding { draft.node ?? target.machine.node } set: { draft.send(to: $0 == target.machine.node ? nil : $0) },
                    choices: nodes.map { Choice($0.id, $0.id) }
                )
            }
        }
        if draft.isFull {
            Field(title: "Stockage") {
                StorageChoice(
                    storages: storages, original: originalStorages, size: size,
                    selection: Binding { draft.storage } set: { name in draft.put(on: storages.first { $0.name == name }) }
                )
            }
        }
        if draft.isFull || !pools.isEmpty {
            AdvancedFold {
                if draft.isFull, target.machine.kind == .virtualMachine, draft.format != nil { FormatField(selection: $draft.format) }
                VStack(spacing: 0) {
                    if draft.isFull { BandwidthRow(limit: $draft.bandwidth) }
                    PoolRow(pools: pools, selection: $draft.pool)
                }
            }
        }
    }

    private var moments: some View {
        // Three lines and the top of the next one: the rest of the sheet stays in sight.
        UpTo(height: 190) {
            ScrollView {
                ChoiceGrid(minimum: 240) {
                    MomentCard(
                        title: "Maintenant", detail: presentCanBeCopied ? target.session.status(of: target.machine).text : "Une fois éteinte",
                        symbol: "clock", isSelected: draft.snapshot == nil
                    ) { draft.snapshot = nil }
                        .disabled(!presentCanBeCopied)
                    ForEach(snapshots) { snapshot in
                        MomentCard(title: snapshot.id, detail: snapshot.takenAt.precise, symbol: "camera", isSelected: draft.snapshot == snapshot.id) {
                            draft.snapshot = snapshot.id
                        }
                    }
                }
            }
            .scrollIndicators(.never)
        }
    }

    private var snapshots: [Snapshot] { target.file.snapshots.value ?? [] }

    /// Proxmox does not copy the disks of a container under its feet.
    private var presentCanBeCopied: Bool { target.machine.kind == .virtualMachine || target.machine.load == nil }

    /// Those that take its disks. Another host has to reach them too.
    private var storages: [Storage] { target.snapshot.diskStorages(for: target.machine).filter { draft.node == nil || $0.isShared } }

    /// Where the clone can be made: on another host only when it reaches everything the original is made of, down to the disc in its drive.
    private var nodes: [Node] {
        let shared = Set(target.snapshot.storages.filter(\.isShared).map(\.name))
        let used = Set(target.file.configuration.disks.filter { $0.use != .unused }.compactMap(\.storage))
        return target.snapshot.nodes.filter { $0.id == target.machine.node || $0.isOnline && used.isSubset(of: shared) }
    }

    /// Proxmox leaves out those that are unplugged.
    private var disks: [Disk] { target.file.configuration.ownDisks.filter { $0.use != .unused } }
    private var originalStorages: Set<String> { Set(disks.compactMap(\.storage)) }
    private var size: Int64 { disks.compactMap(\.size).reduce(0, +) }
}

nonisolated extension Configuration {
    /// The disks that belong to the machine and follow it, unlike an installer in its drive.
    var ownDisks: [Disk] {
        disks.filter { disk in
            switch disk.use {
            case .data, .folder, .unused: disk.storage != nil
            case .media, .firmware, .trustedModule: false
            }
        }
    }
}
