import Foundation
import ProxmoxKit

nonisolated extension ServerCopy {
    func takeSnapshot(_ name: Snapshot.ID, notes: String, keepsMemory: Bool, of machine: MachineCopy) throws(ProxmoxError) -> Work {
        if ["current", "pending"].contains(name) { throw .rejected("unable to use snapshot name '\(name)' (reserved name)") }
        let kind = machine.taskPrefix + "snapshot"
        if machine.isTemplate { return .failing(kind, on: machine, because: "you can't take a snapshot if it's a template") }
        if machine.snapshots.contains(where: { $0.snapshot.id == name }) { return .failing(kind, on: machine, because: "snapshot name '\(name)' already used") }
        // There are none of a folder or a disk of the host itself.
        if machine.current.disks.contains(where: { $0.volume.hasPrefix("/") }) { return .failing(kind, on: machine, because: "snapshot feature is not available") }

        let storage = keepsMemory && machine.isOn && machine.kind == .virtualMachine ? try memoryStorage(of: machine) : nil
        var log = storage.map { ["saving VM state and RAM using storage '\($0)'"] } ?? []
        for disk in machine.current.volumes {
            if machine.kind == .virtualMachine { log.append("snapshotting 'drive-\(disk.id)' (\(disk.volume))") }
            log.append(WorkLog.created("snap_\(disk.volumeName)_\(name)"))
        }
        return Work(kind, on: machine, seconds: storage == nil ? 1.5 : 3, lock: "snapshot", log: log) { (machine, storages) throws(ProxmoxError) in
            var configuration = machine.current
            for slot in configuration.slots(of: "unused") { configuration[slot] = nil }
            var memory: VolumeCopy?
            if let storage { memory = try storages.allocateMemory(of: machine, on: storage, named: name) }
            let snapshot = Snapshot(id: name, takenAt: .now, notes: nil, holdsMemory: memory != nil, parent: configuration["parent"])
            machine.snapshots.insert(.init(snapshot: snapshot, configuration: configuration, memory: memory?.id), at: 0)
            machine.snapshots[0].change(notes: notes)
            machine.set("parent", to: name)
        }
    }

    func restoreSnapshot(_ name: Snapshot.ID, of machine: MachineCopy) -> Work {
        let kind = machine.taskPrefix + "rollback"
        guard let target = machine.snapshots.first(where: { $0.snapshot.id == name }) else {
            return .failing(kind, on: machine, because: "snapshot '\(name)' does not exist")
        }
        let log = target.configuration.volumes.flatMap { [WorkLog.removed($0.volumeName), WorkLog.created($0.volumeName)] }
        return Work(kind, on: machine, seconds: 2, lock: "rollback", log: log) { (machine, storages) throws(ProxmoxError) in
            let written = machine.configuration
            let plugged = (written.disks + machine.current.disks).map(\.volume)
            machine.run = nil
            machine.configuration = target.configuration
            machine.configuration["parent"] = name
            // These are about the machine, not about a moment of it.
            for option in ["description"] + written.slots(of: "unused") { machine.configuration[option] = written[option] }
            for disk in target.configuration.volumes { if let size = disk.size { storages[disk.volume]?.size = size } }
            // Not part of snapshots, and made again when it is missing.
            for disk in target.configuration.disks where disk.isCloudInit && storages[disk.volume] == nil {
                _ = try storages.allocate(machine.diskKind, of: 4 << 20, for: machine.id, on: disk.storage ?? "", named: disk.volumeName)
            }
            machine.keepUnplugged(plugged, on: &storages)
            // With its memory, it goes on from there. Otherwise it stays off.
            if target.memory != nil { machine.start() }
        }
    }

    func deleteSnapshot(_ name: Snapshot.ID, of machine: MachineCopy) -> Work {
        let kind = machine.taskPrefix + "delsnapshot"
        guard let target = machine.snapshots.first(where: { $0.snapshot.id == name }) else {
            return .failing(kind, on: machine, because: "snapshot '\(name)' does not exist")
        }
        let log = target.configuration.volumes.map { WorkLog.removed("snap_\($0.volumeName)_\(name)") }
        return Work(kind, on: machine, lock: "snapshot-delete", log: log) { machine, storages in
            if let memory = target.memory { storages[memory] = nil }
            machine.snapshots.removeAll { $0.snapshot.id == name }
            // What came after it now comes after the one before.
            let parent = target.snapshot.parent
            for index in machine.snapshots.indices where machine.snapshots[index].snapshot.parent == name { machine.snapshots[index].change(parent: parent) }
            if machine.configuration["parent"] == name { machine.set("parent", to: parent) }
            // It may have been the last to need a disk that has been unplugged since.
            machine.keepUnplugged(target.configuration.volumes.map(\.volume), on: &storages)
        }
    }
}

nonisolated extension MachineCopy.SnapshotCopy {
    fileprivate mutating func change(parent: Snapshot.ID?) {
        snapshot = Snapshot(id: snapshot.id, takenAt: snapshot.takenAt, notes: snapshot.notes, holdsMemory: snapshot.holdsMemory, parent: parent)
    }

    /// They come back without the blanks around them.
    mutating func change(notes: String) {
        let notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        snapshot = Snapshot(id: snapshot.id, takenAt: snapshot.takenAt, notes: notes.isEmpty ? nil : notes, holdsMemory: snapshot.holdsMemory, parent: snapshot.parent)
    }
}
