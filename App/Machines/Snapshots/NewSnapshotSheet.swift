import ProxmoxKit
import SwiftUI

struct NewSnapshotSheet: View {
    let session: ServerSession
    let machine: Machine
    let file: MachineFile
    /// Once the snapshot is on its way.
    var launched: () -> Void = {}

    @State private var name = ""
    @State private var notes = ""
    @State private var keepsMemory = true

    var body: some View {
        let check = SnapshotName.check(name, among: file.snapshots.value?.map(\.id) ?? [])
        SheetFrame(title: "Prendre un instantané", symbol: "camera", confirmation: "Prendre l’instantané", isReady: check == .valid) {
            let job = MachineJob.takeSnapshot(
                name: name, notes: notes.trimmingCharacters(in: .whitespacesAndNewlines), keepsMemory: memory != nil && keepsMemory
            )
            Task { await session.launch(job, on: machine) }
            launched()
        } content: {
            Field(title: "Nom") {
                CheckedEntry(title: "Nom", text: $name, prompt: "avant-mise-a-jour", check: check)
                    .onChange(of: name) { _, typed in name = SnapshotName.spelled(typed) }
            }
            if let memory {
                Field(title: "Contenu") {
                    HStack(spacing: 10) {
                        ChoiceCard(title: "Disques et mémoire", detail: "\(Amount.text(memory)) de mémoire", isSelected: keepsMemory) { keepsMemory = true } picture: {
                            SnapshotPicture(holdsMemory: true)
                        }
                        ChoiceCard(title: "Disques", detail: "Sans la mémoire", isSelected: !keepsMemory) { keepsMemory = false } picture: {
                            SnapshotPicture(holdsMemory: false)
                        }
                    }
                }
            }
            Field(title: "Notes") {
                ParagraphEntry(title: "Notes", text: $notes, lines: 3...6)
            }
        }
    }

    /// What could be kept of the memory. `nil` when there is none to keep: a container, or a machine that is off.
    private var memory: Int64? {
        machine.kind == .virtualMachine ? machine.load?.memory : nil
    }
}

/// What a snapshot takes: the disks, with or without the memory.
private struct SnapshotPicture: View {
    let holdsMemory: Bool

    var body: some View {
        HStack(spacing: 16) {
            VStack(spacing: 4) {
                ForEach(0..<3, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Metric.disk.color)
                        .frame(width: 46, height: 12)
                        .overlay(alignment: .trailing) {
                            Circle().fill(Theme.page).frame(width: 4, height: 4).padding(.trailing, 5)
                        }
                }
            }
            VStack(spacing: 3) {
                pins
                RoundedRectangle(cornerRadius: 3)
                    .fill(holdsMemory ? Metric.memory.color : Theme.track)
                    .frame(width: 46, height: 26)
                pins
            }
        }
    }

    private var pins: some View {
        HStack(spacing: 4) {
            ForEach(0..<6, id: \.self) { _ in
                Rectangle().fill(holdsMemory ? Metric.memory.color : Theme.track).frame(width: 3, height: 5)
            }
        }
    }
}
