import ProxmoxKit
import SwiftUI

/// The life of a machine as a line that goes down from the present, and the moments it can go back to.
struct SnapshotsPage: View {
    let session: ServerSession
    let machine: Machine
    let file: MachineFile

    @State private var isTaking = false
    @State private var target: Snapshot?

    var body: some View {
        ReadingView(reading: file.snapshots) { snapshots in
            let lineage = lineage(of: snapshots)
            VStack(alignment: .leading, spacing: 0) {
                present(lineage, isFirst: lineage.steps.isEmpty)
                if lineage.steps.isEmpty {
                    FirstSnapshotRow(birth: file.setup.value?.current.birth) { isTaking = true }
                        .disabled(!canTake)
                }
                ForEach(lineage.steps) { step in
                    SnapshotRow(session: session, machine: machine, file: file, step: step, laneCount: lineage.laneCount) { target = step.snapshot }
                }
            }
            .padding(.horizontal, Spacing.inset)
            .padding(.top, 6)
            .background(Theme.block, in: .rect(cornerRadius: Radius.block))
            .animation(Motion.layout, value: lineage)
            .sheet(isPresented: $isTaking) {
                NewSnapshotSheet(session: session, machine: machine, file: file)
            }
            .sheet(item: $target) { target in
                GoBackSheet(session: session, machine: machine, target: target, lastKept: snapshots.first { $0.id == origin })
            }
        }
    }

    private func present(_ lineage: Lineage, isFirst: Bool) -> some View {
        LineageRow(laneCount: lineage.laneCount, leaving: isFirst ? Lineage.Line(lane: 0, isPast: false) : lineage.present) {
            MachineTile(session: session, machine: machine)
        } content: {
            HStack {
                Text("Maintenant")
                    .font(.blockTitle)
                    .foregroundStyle(Theme.ink)
                Spacer()
                if !isFirst {
                    Button { isTaking = true } label: { Label("Prendre un instantané", systemImage: "camera") }
                        .buttonStyle(.primary)
                        .disabled(!canTake)
                        .help(machine.state == .template ? "Un modèle ne change pas\u{00A0}: il n’a pas d’instantané" : "")
                }
            }
        }
    }

    private var origin: Snapshot.ID? { file.setup.value?.current.origin }

    private var canTake: Bool { !session.isWorking(on: machine) && machine.state != .template }

    /// With the one that is being taken, in its place.
    private func lineage(of snapshots: [Snapshot]) -> Lineage {
        guard let job = session.jobs[machine.id], job.isRunning, case .takeSnapshot(let name, let notes, let keepsMemory) = job.action,
              !snapshots.contains(where: { $0.id == name })
        else { return Lineage(snapshots, origin: origin) }
        let coming = Snapshot(id: name, takenAt: .distantFuture, notes: notes.isEmpty ? nil : notes, holdsMemory: keepsMemory, parent: origin)
        return Lineage(snapshots + [coming], origin: name)
    }
}
