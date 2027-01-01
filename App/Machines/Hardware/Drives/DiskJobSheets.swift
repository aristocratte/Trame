import ProxmoxKit
import SwiftUI

/// Makes a disk larger, right away.
struct GrowSheet: View {
    let session: ServerSession
    let snapshot: ClusterSnapshot
    let machine: Machine
    let disk: Disk

    private let scale: SizeScale
    @State private var size: Int

    init(session: ServerSession, snapshot: ClusterSnapshot, machine: Machine, disk: Disk) {
        (self.session, self.snapshot, self.machine, self.disk) = (session, snapshot, machine, disk)
        let storage = snapshot.diskStorages(for: machine).first { $0.name == disk.storage }
        scale = SizeScale(current: Double(disk.size ?? 0) / 1_073_741_824, free: storage?.freeSpace ?? 0)
        _size = State(initialValue: scale.suggestion)
    }

    var body: some View {
        SheetFrame(title: "Agrandir \(disk.id)", symbol: "internaldrive", confirmation: "Agrandir à \(size)\u{00A0}Go") {
            let job = MachineJob.growDisk(disk.id, to: Int64(size) << 30)
            Task { await session.launch(job, on: machine) }
        } content: {
            DiskSizeField(size: $size, scale: scale, storage: disk.storage ?? "")
                .help("Un disque ne se réduit pas ensuite.")
        }
    }
}

/// Hands a disk over to another machine, right away.
struct GiveSheet: View {
    let session: ServerSession
    let machine: Machine
    let disk: Disk
    /// Of the same kind, on the same node.
    let others: [Machine]

    @State private var target: Machine.ID?
    /// What the other machine has, to find a slot that is free.
    @State private var setup: Reading<MachineSetup> = .pending
    @State private var slot = ""

    var body: some View {
        SheetFrame(title: "Transférer \(disk.id)", symbol: "arrow.left.arrow.right", confirmation: "Transférer", isReady: !slot.isEmpty) {
            guard let target else { return }
            let job = MachineJob.giveDisk(disk.id, to: target, slot: slot)
            Task { await session.launch(job, on: machine) }
        } content: {
            Field(title: "Machine") {
                VStack(spacing: 6) {
                    ForEach(others) { other in
                        ChoiceLine(title: other.name, detail: other.reference, isSelected: target == other.id) { target = other.id }
                    }
                }
            }
            if target != nil {
                ReadingView(reading: setup) { setup in
                    let taken = Inventory(running: setup.current, stored: setup.next, wanted: setup.next).everything
                    if machine.kind == .virtualMachine, !slot.isEmpty {
                        Field(title: "Emplacement") { SlotField(slots: DriveSlots(taken: taken), slot: $slot) }
                    }
                }
            }
        }
        .task(id: target) { await findSlot() }
    }

    private func findSlot() async {
        (setup, slot) = (.pending, "")
        guard let other = others.first(where: { $0.id == target }) else { return }
        do {
            let found = try await session.link.setup(of: other)
            guard !Task.isCancelled else { return }
            setup = .ready(found)
            let slots = DriveSlots(taken: Inventory(running: found.current, stored: found.next, wanted: found.next).everything)
            slot = slots.slot(for: disk, in: other.kind) ?? ""
        } catch {
            setup = .failed(error.explanation)
        }
    }
}
