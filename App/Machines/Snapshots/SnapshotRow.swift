import ProxmoxKit
import SwiftUI

/// A snapshot on the line, and what can be done with it.
struct SnapshotRow: View {
    let session: ServerSession
    let machine: Machine
    let file: MachineFile
    let step: Lineage.Step
    let laneCount: Int
    let goBack: () -> Void

    @State private var isEditing = false
    @State private var isDeleting = false

    private var snapshot: Snapshot { step.snapshot }

    var body: some View {
        LineageRow(lane: step.lane, laneCount: laneCount, arriving: step.arriving, leaving: step.leaving, passing: step.passing) {
            IconTile(symbol: "camera", tint: activity == nil ? nil : Theme.accent)
        } content: {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(snapshot.id)
                        .font(.label)
                        .foregroundStyle(Theme.ink)
                        .textSelection(.enabled)
                    HStack(spacing: 14) {
                        if let activity {
                            Text(activity).foregroundStyle(Theme.accent)
                        } else {
                            Text(snapshot.takenAt.precise)
                            Text(snapshot.takenAt.ago)
                        }
                        if snapshot.holdsMemory {
                            HStack(spacing: 5) {
                                Image(systemName: Metric.memory.symbol)
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(Metric.memory.color)
                                Text("Avec la mémoire")
                            }
                        }
                    }
                    .font(.small)
                    .monospacedDigit()
                    .foregroundStyle(Theme.secondary)
                    EditableNotes(notes: snapshot.notes, isEditing: $isEditing) { snapshot.notes ?? "" } save: { notes throws(ProxmoxError) in
                        try await session.link.write(notes: notes, on: snapshot.id, of: machine)
                        await file.load(machine, from: session)
                    }
                    .padding(.top, 3)
                }
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    Button("Revenir ici", action: goBack)
                        .buttonStyle(.secondary)
                        .help("Remet les disques et les réglages comme ils étaient (rollback)")
                    IconMenu(title: "Autres actions") {
                        Button(snapshot.notes == nil ? "Ajouter des notes" : "Modifier les notes", systemImage: "pencil") {
                            withAnimation(Motion.layout) { isEditing = true }
                        }
                        Divider()
                        Button("Supprimer", systemImage: "trash", role: .destructive) { isDeleting = true }
                    }
                    .popover(isPresented: $isDeleting, arrowEdge: .bottom) {
                        Confirmation(
                            question: "Supprimer \(snapshot.id)\u{00A0}?",
                            consequence: "Il ne sera plus possible de revenir au \(snapshot.takenAt.precise). La machine ne change pas.",
                            confirmation: "Supprimer"
                        ) {
                            Task { await session.launch(.deleteSnapshot(snapshot.id), on: machine) }
                        }
                    }
                }
                .disabled(session.isWorking(on: machine))
            }
        }
    }

    /// What is being done to it.
    private var activity: String? {
        guard let job = session.jobs[machine.id], job.isRunning else { return nil }
        return switch job.action {
        case .takeSnapshot(snapshot.id, _, _): "En cours"
        case .restoreSnapshot(snapshot.id): "Retour en cours"
        case .deleteSnapshot(snapshot.id): "Suppression en cours"
        default: nil
        }
    }
}
