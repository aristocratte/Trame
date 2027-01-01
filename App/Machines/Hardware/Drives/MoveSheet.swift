import ProxmoxKit
import SwiftUI

/// Where a disk goes, and what it is written in there, as it is being chosen.
nonisolated struct DiskMoveDraft {
    let disk: Disk
    let kind: Machine.Kind
    private(set) var storage: Storage?
    /// `nil` where there is no choice.
    var format: DiskFormat?
    var deletesOriginal = false

    /// Starts where there is the most room. Its own storage comes last: it only takes the disk in another format.
    init(_ disk: Disk, of kind: Machine.Kind, among storages: [Storage]) {
        (self.disk, self.kind) = (disk, kind)
        let others = storages.filter { $0.name != disk.storage }.max { ($0.usage?.free ?? 0) < ($1.usage?.free ?? 0) }
        if let first = others ?? storages.first { put(on: first) }
    }

    mutating func put(on storage: Storage) {
        self.storage = storage
        format = formats.first { $0 == storage.bestFormat } ?? formats.first
    }

    /// Empty where there is no choice.
    var formats: [DiskFormat] {
        guard let storage, storage.holdsFiles, disk.takesFormats(in: kind) else { return [] }
        return DiskFormat.allCases.filter { storage.name != disk.storage || $0 != disk.format }
    }

    /// `nil` when it has nowhere to go.
    var job: MachineJob? {
        guard let storage else { return nil }
        if let format { return .convertDisk(disk.id, to: format, on: storage.name, deletesOriginal: deletesOriginal) }
        return .moveDisk(disk.id, to: storage.name, deletesOriginal: deletesOriginal)
    }
}

/// Moves a disk to another storage, or writes it in another format, right away.
struct MoveSheet: View {
    let session: ServerSession
    let machine: Machine
    let disk: Disk
    let storages: [Storage]
    @State private var draft: DiskMoveDraft

    /// - Parameter storages: where it can go.
    init(session: ServerSession, machine: Machine, disk: Disk, storages: [Storage]) {
        (self.session, self.machine, self.disk, self.storages) = (session, machine, disk, storages)
        _draft = State(initialValue: DiskMoveDraft(disk, of: machine.kind, among: storages))
    }

    var body: some View {
        SheetFrame(title: "Déplacer \(disk.id)", symbol: "arrow.right.circle", confirmation: "Déplacer", isReady: draft.job != nil) {
            guard let job = draft.job else { return }
            Task { await session.launch(job, on: machine) }
        } content: {
            Field(title: "Vers") {
                StorageCards(storages: storages, added: disk.size, selection: Binding { draft.storage?.name ?? "" } set: { name in
                    if let storage = storages.first(where: { $0.name == name }) { draft.put(on: storage) }
                })
            }
            if !draft.formats.isEmpty { FormatField(choices: draft.formats, selection: $draft.format) }
            Field(title: "L’original") {
                Segments(choices: [Choice(false, "Garder, débranché"), Choice(true, "Détruire")], selection: $draft.deletesOriginal)
            }
        }
    }
}
