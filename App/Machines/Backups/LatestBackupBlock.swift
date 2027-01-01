import ProxmoxKit
import SwiftUI

/// How long the machine has gone without a backup, or the one that is being made.
struct LatestBackupBlock: View {
    let session: ServerSession
    let machine: Machine
    let file: MachineFile
    let backups: [MachineFile.Backup]
    let backUp: () -> Void

    @Environment(Navigator.self) private var navigator

    var body: some View {
        VStack(spacing: 0) {
            if destination != nil || task != nil {
                Block(title: "Sauvegarde en cours", detail: destination.map { "sur \($0)" }) {
                    RunningTaskGauge(session: session, task: task)
                } actions: {
                    Button("Voir le journal") { navigator.open(navigator.place.subject, tab: .tasks, on: task?.id) }
                        .buttonStyle(.quiet)
                }
            } else if let latest = backups.first?.volume.createdAt {
                Block(title: "Dernière sauvegarde", detail: latest.ago) {
                    BackupDaysStrip(backups: backups.compactMap(\.volume.createdAt))
                } actions: {
                    button("Sauvegarder")
                }
            } else {
                FirstBackup(birth: file.setup.value?.current.birth) { button("Faire la première sauvegarde") }
            }
        }
        .onChange(of: task?.id) { _, running in
            // Nobody waits for the end of one that was started elsewhere.
            if running == nil, destination == nil { Task { await file.load(machine, from: session) } }
        }
    }

    private func button(_ title: String) -> some View {
        Button(action: backUp) { Label(title, systemImage: "archivebox") }
            .buttonStyle(.primary)
            .disabled(session.isWorking(on: machine) || session.backupStorages(for: machine).isEmpty)
    }

    /// The one under way, whoever started it: a scheduled one, for example.
    private var task: TaskRecord? {
        session.tasks.first { $0.isRunning && $0.kind == "vzdump" && $0.subject == String(machine.id) }
    }

    /// Where the one started from here goes.
    private var destination: String? {
        guard let job = session.jobs[machine.id], job.isRunning, case .backUp(let options) = job.action else { return nil }
        return options.storage
    }
}

/// A machine that nothing could bring back.
private struct FirstBackup<Action: View>: View {
    /// When the machine was created, if it remembers.
    let birth: Date?
    @ViewBuilder let action: Action

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) {
                    statement
                    Spacer(minLength: 12)
                    action
                }
                VStack(alignment: .leading, spacing: 16) {
                    statement
                    action
                }
            }
            BackupDaysStrip(backups: [], pointsAtToday: true)
        }
        .padding(Spacing.inset)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var statement: some View {
        HStack(spacing: 16) {
            IconTile(symbol: "archivebox", tint: Theme.accent, side: 46)
            Text(birth.map { "\($0.age) sans sauvegarde" } ?? "Aucune sauvegarde")
                .font(.figure)
                .monospacedDigit()
                .foregroundStyle(Theme.ink)
                .fixedSize()
        }
    }
}
