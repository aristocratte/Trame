import ProxmoxKit
import SwiftUI

/// What can be done with the machines that are chosen, all at once.
struct CrowdBar: View {
    let session: ServerSession
    let snapshot: ClusterSnapshot
    @Binding var chosen: Set<Machine.ID>
    @State private var isBackingUp = false

    private var crowd: MachineCrowd {
        MachineCrowd(machines: snapshot.machines.filter { chosen.contains($0.id) }, busy: Set(session.jobs.filter(\.value.isRunning).keys))
    }

    var body: some View {
        let crowd = crowd
        FloatingBar {
            Text(crowd.machines.count == 1 ? "1 machine" : "\(crowd.machines.count) machines")
                .contentTransition(.numericText())
                .padding(.trailing, 6)
            Button("Démarrer") { launch(.power(.start), on: crowd.targets(of: .start)) }
                .buttonStyle(.secondary)
                .disabled(crowd.targets(of: .start).isEmpty)
            asking("Redémarrer", .reboot, crowd.targets(of: .reboot))
            asking("Éteindre", .shutdown, crowd.targets(of: .shutdown))
            Button("Sauvegarder…") { isBackingUp = true }
                .buttonStyle(.secondary)
                .disabled(crowd.backUpTargets.isEmpty)
            IconButton(symbol: "xmark", title: "Ne plus rien choisir", isFilled: false) { withAnimation(Motion.layout) { chosen = [] } }
        }
        .sheet(isPresented: $isBackingUp) { CrowdBackupSheet(session: session, machines: crowd.backUpTargets) { chosen = [] } }
    }

    private func asking(_ title: String, _ action: PowerAction, _ machines: [Machine]) -> some View {
        ConfirmButton(
            question: machines.count == 1 ? "\(title) \(machines.sentence)\u{00A0}?" : "\(title) \(machines.count) machines\u{00A0}?",
            consequence: machines.count == 1 ? "Elle ne répondra plus pendant ce temps." : "\(machines.sentence) ne répondront plus pendant ce temps.", confirmation: title
        ) { launch(.power(action), on: machines) } label: { Text(title) }
            .buttonStyle(.secondary)
            .disabled(machines.isEmpty)
    }

    private func launch(_ job: MachineJob, on machines: [Machine]) {
        for machine in machines { Task { await session.launch(job, on: machine) } }
        withAnimation(Motion.layout) { chosen = [] }
    }
}

/// One backup of each, one after the other: Proxmox would only make them wait for one another.
private struct CrowdBackupSheet: View {
    let session: ServerSession
    let machines: [Machine]
    let launched: () -> Void

    @State private var storage = ""
    @State private var mode = BackupOptions.Mode.snapshot

    /// Those that every one of them can reach.
    private var storages: [Storage] {
        machines.dropFirst().reduce(machines.first.map(session.backupStorages) ?? []) { common, machine in
            let names = Set(session.backupStorages(for: machine).map(\.name))
            return common.filter { names.contains($0.name) }
        }
    }

    var body: some View {
        SheetFrame(title: machines.count == 1 ? "Sauvegarder \(machines.sentence)" : "Sauvegarder \(machines.count) machines", symbol: "archivebox", confirmation: "Sauvegarder", isReady: !storages.isEmpty, width: 620) {
            let (machines, storage, mode) = (machines, storage, mode)
            Task { for machine in machines { await session.launch(.backUp(BackupOptions(storage: storage, mode: mode, notes: machine.name)), on: machine) } }
            launched()
        } content: {
            Field(title: "Stockage") {
                if storages.isEmpty { Explanation(text: "Aucun stockage n’accepte de sauvegardes de toutes ces machines.") } else { StorageCards(storages: storages, added: nil, selection: $storage) }
            }
            if machines.contains(where: { $0.load != nil }) {
                Field(title: "Pendant la copie, les machines") {
                    HStack(spacing: 10) {
                        ForEach(BackupOptions.Mode.allCases, id: \.self) { mode in
                            ChoiceCard(title: mode.title, isSelected: self.mode == mode) { self.mode = mode } picture: { BackupModePicture(mode: mode, kind: .virtualMachine) }
                        }
                    }
                }
            }
        }
        .onAppear { storage = storages.roomiest?.name ?? "" }
    }
}
