import Foundation
import ProxmoxKit

nonisolated extension ServerCopy {
    func grow(_ slot: Disk.ID, of machine: MachineCopy, to size: Int64) throws(ProxmoxError) -> Work {
        guard let disk = machine.current.disk(slot), disk.use != .unused, let volume = storages[disk.volume] else { throw .rejected("disk '\(slot)' does not exist") }
        if disk.use == .media { throw .rejected("you can't resize a cdrom") }
        if size < volume.size { throw .rejected(machine.kind == .container ? "unable to shrink disk size" : "shrinking disks is not supported") }
        if size == volume.size, machine.kind == .container { throw .rejected("disk is already at specified size") }

        func extents(_ size: Int64) -> String { String(format: "%.2f GiB (%lld extents)", Double(size) / 1_073_741_824, size >> 22) }
        var log = [
            "  Size of logical volume pve/\(volume.name) changed from \(extents(volume.size)) to \(extents(size)).",
            "  Logical volume pve/\(volume.name) successfully resized.",
        ]
        if machine.kind == .container {
            log.append("The filesystem on /dev/mapper/pve-\(volume.name.replacing("-", with: "--")) is now \(size >> 12) (4k) blocks long.")
        }
        return Work("resize", on: machine, log: log) { machine, storages in
            storages[volume.id]?.size = size
            machine.rewriteDisk(on: volume.id) { $0["size"] = size.proxmoxSize }
            // The file system has grown with it, and nobody has measured it since.
            if slot == "rootfs", case .measured(let load, _) = machine.run?.figures { machine.run?.figures = .measured(load, fileSystem: nil) }
        }
    }

    func move(_ slot: Disk.ID, of machine: MachineCopy, to storage: String, deletesOriginal: Bool) throws(ProxmoxError) -> Work {
        let isContainer = machine.kind == .container
        if isContainer, machine.isOn { throw .rejected("cannot move volumes of a running container") }
        guard let disk = machine.current.disk(slot), let volume = storages[disk.volume] else { throw .rejected("disk '\(slot)' does not exist") }
        if disk.use == .media { throw .rejected("you can't move a cdrom") }
        if !isContainer, disk.storage == storage { throw .rejected("you can't move to the same storage with same format") }
        if deletesOriginal, machine.isKept(volume.id) { throw .rejected("you can't move a \(isContainer ? "volume" : "disk") with snapshots and delete the source") }
        try storages.check(storage, accepts: volume.kind)

        var log = [WorkLog.created(storages.freeName(for: machine.id, on: storage))]
        if isContainer { log += WorkLog.formatted(volume.size) } else { log = ["create full clone of drive \(slot) (\(volume.id))"] + log + WorkLog.transfer(of: volume.size) }
        if deletesOriginal { log.append(WorkLog.removed(volume.name)) }
        let kind = isContainer ? "move_volume" : "qmmove"
        return Work(kind, on: machine, seconds: Work.seconds(toCopy: volume.size), lock: isContainer ? "disk" : nil, log: log) { (machine, storages) throws(ProxmoxError) in
            let copy = try storages.allocate(volume.kind, of: volume.size, holding: volume.content, for: machine.id, on: storage)
            machine.rewriteDisk(on: volume.id) { $0.main = copy.id }
            if deletesOriginal { storages[volume.id] = nil } else { machine.keepUnplugged([volume.id], on: &storages) }
        }
    }

    func give(_ slot: Disk.ID, of machine: MachineCopy, to target: Machine.ID, as newSlot: Disk.ID) throws(ProxmoxError) -> Work {
        let (id, isContainer) = (machine.id, machine.kind == .container)
        if target == id { throw .invalid("target-vmid", "must be different than source VMID to \(isContainer ? "move" : "reassign") disk to another \(isContainer ? "container" : "VM")") }
        if isContainer, [slot, newSlot].contains("rootfs") { throw .rejected("Cannot move to/from 'rootfs'") }
        if isContainer, slot.hasPrefix("unused"), !newSlot.hasPrefix("unused") { throw .rejected("Moving an unused volume to a used one is not possible") }
        let receiver = try self.machine(target, machine.kind)
        try receiver.checkIsFree()
        if machine.isTemplate || receiver.isTemplate { throw .rejected(isContainer ? "Can't move volumes from or to template CT" : "Can't move disks from or to template VMs") }
        guard let disk = machine.configuration.disk(slot), let volume = storages[disk.volume] else {
            throw .rejected(isContainer ? "volume '\(slot)' for container '\(id)' does not exist" : "Disk '\(slot)' for VM '\(id)' does not exist")
        }
        if disk.use == .media { throw .rejected("CD drive contents can't be moved to another VM") }
        if receiver.configuration[newSlot] != nil {
            throw .rejected(isContainer
                ? "Target volume key '\(newSlot)' is already in use for container '\(target)'"
                : "Target disk key '\(newSlot)' is already in use for VM '\(target)'")
        }
        if machine.isKept(volume.id) {
            throw .rejected(isContainer ? "Cannot move volume used by a snapshot to another container" : "Can't move disk used by a snapshot to another VM")
        }
        if machine.isOn, disk.use != .unused {
            throw .rejected(isContainer
                ? "Cannot move in-use volume while the source CT is running - detach or shutdown first"
                : "Cannot move disk to another VM while the source VM is running - detach first")
        }

        let what = isContainer ? (disk: "volume", machine: "container") : (disk: "disk", machine: "VM")
        let log = [
            "moving \(what.disk) '\(slot)' from \(what.machine) '\(id)' to '\(target)'",
            WorkLog.renamed(volume.name, to: storages.freeName(for: target, on: volume.storage)),
            "removing \(what.disk) '\(slot)' from \(what.machine) '\(id)' config",
        ]
        return Work(kind: isContainer ? "move_volume" : "qmmove", subject: "\(id)-\(slot)>\(target)-\(newSlot)", log: log, holds: [id: .file, target: .file]) {
            (server) throws(ProxmoxError) in
            var (giver, receiver) = (try server.machine(id, machine.kind), try server.machine(target, machine.kind))
            let renamed = server.storages.rename(volume.id, for: target)
            var fields = Fields(newSlot.hasPrefix("unused") ? "" : giver.configuration[slot] ?? "")
            fields.main = renamed
            if !newSlot.hasPrefix("unused") { fields["size"] = volume.size.proxmoxSize }
            giver.set(slot, to: nil)
            giver.forgetInBootOrder(slot)
            let before = receiver.current
            receiver.configuration[newSlot] = fields.text
            if receiver.isOn, Hotplug.takes(newSlot, from: before, to: receiver.configuration, receiver.kind) { receiver.set(newSlot, to: fields.text) }
            (server.machines[id], server.machines[target]) = (giver, receiver)
        }
    }

    /// Straight from its storage: whatever still names it is not told.
    func deleteVolume(_ id: Volume.ID) throws(ProxmoxError) -> Work {
        guard let volume = storages[id] else { throw .rejected("volume '\(id)' does not exist") }
        let user = machines.values.first { $0.isOn && $0.current.disks.contains { $0.volume == id } }
        let reason: String? = if volume.isProtected {
            "cannot remove protected volume '\(volume.name)' on '\(volume.storage)'"
        } else if let user {
            "lvremove 'pve/\(volume.name)' error:   Logical volume pve/\(volume.name) \(user.kind == .container ? "contains a filesystem in use." : "in use.")"
        } else {
            nil
        }
        return Work(kind: "imgdel", subject: (volume.machine.map { "\($0)@" } ?? "") + volume.storage, log: reason == nil ? ["Removed volume '\(id)'"] : []) {
            (server) throws(ProxmoxError) in
            if let reason { throw .rejected(reason) }
            server.storages[id] = nil
        }
    }
}
