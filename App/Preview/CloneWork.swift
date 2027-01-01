import Foundation
import ProxmoxKit

nonisolated extension ServerCopy {
    /// The new machine is there from the start, locked until its disks are copied.
    mutating func clone(_ machine: MachineCopy, _ options: CloneOptions) throws(ProxmoxError) -> Work {
        let (id, isContainer) = (options.id, machine.kind == .container)
        if let fault = ProxmoxCatalog.fault(inNumber: id) { throw .invalid("newid", fault) }
        if !options.name.isEmpty, !ProxmoxCatalog.isHostName(options.name) {
            throw .invalid(isContainer ? "hostname" : "name", "invalid format - value does not look like a valid DNS name")
        }
        if let taken = machines[id] {
            throw .rejected(isContainer ? "\(taken.label) \(id) already exists on node '\(RecordedServer.node)'" : "unable to create VM \(id): config file already exists")
        }
        if options.storage != nil, !options.isFull { throw .rejected("parameter 'storage' not allowed for linked clones") }

        var configuration = machine.current
        if let name = options.snapshot {
            guard let snapshot = machine.snapshots.first(where: { $0.snapshot.id == name }) else { throw .rejected("snapshot '\(name)' does not exist") }
            configuration = snapshot.configuration
        } else if machine.isOn, options.isFull {
            if isContainer { throw .rejected("Cannot do full clones on a running container without snapshots") }
            if configuration["tpmstate0"] != nil { throw .rejected("cannot clone TPM state while VM is running") }
        }

        var (storages, log) = (storages, [String]())
        for slot in configuration.slots(of: "unused") { configuration[slot] = nil }
        for disk in configuration.disks.sorted(by: { $0.id < $1.id }) {
            guard let storage = disk.storage, disk.isCloudInit || configuration.volumes.contains(disk) else { continue }
            // Without a copy, it has to start from something that does not change.
            if !options.isFull, !disk.isCloudInit, !machine.isTemplate, options.snapshot == nil {
                throw .rejected(isContainer ? "Linked clone feature for '\(disk.volume)' is not available" : "Linked clone feature is not supported for drive '\(disk.id)'")
            }
            let copy = try storages.allocate(
                machine.diskKind, of: disk.size ?? 4 << 20, holding: options.isFull ? storages[disk.volume]?.content ?? 0 : 0, for: id, on: options.storage ?? storage,
                named: disk.isCloudInit ? "vm-\(id)-cloudinit" : nil
            )
            let what = isContainer ? (options.isFull ? "mountpoint" : "mount point") : "drive"
            log += ["create \(options.isFull ? "full" : "linked") clone of \(what) \(disk.id) (\(disk.volume))", WorkLog.created(copy.name)]
            if options.isFull { log += isContainer ? WorkLog.formatted(copy.size) : WorkLog.transfer(of: copy.size) }
            configuration[.volume(of: disk.id)] = copy.id
        }
        configuration.becomeAnother(machine.kind, named: options.name)

        let undo = add(MachineCopy(id: id, kind: machine.kind, configuration: configuration), on: storages)
        let copied = options.isFull ? configuration.volumes.compactMap(\.size).reduce(0, +) : 0
        return Work(
            kind: machine.taskPrefix + "clone", subject: String(machine.id), seconds: Work.seconds(toCopy: copied), log: log,
            holds: isContainer ? [machine.id: .lock("disk"), id: .lock("create")] : [machine.id: .file, id: .lock("clone")], undo: undo
        )
    }

    func convertToTemplate(_ machine: MachineCopy) throws(ProxmoxError) -> Work {
        if machine.isTemplate { throw .rejected("you can't convert a template to a template") }
        if !machine.snapshots.isEmpty { throw .rejected("unable to create template, because \(machine.label) contains snapshots") }
        if machine.isOn { throw .rejected("you can't convert a \(machine.label) to template if \(machine.kind == .container ? "the CT" : "VM") is running") }
        /// `base-101-disk-0`
        @Sendable func base(of disk: Disk) -> String { "base-\(disk.volumeName.trimmingPrefix("vm-"))" }
        let disks = machine.configuration.volumes
        let log = disks.map { WorkLog.renamed($0.volumeName, to: base(of: $0)) }
        return Work(machine.taskPrefix + "template", on: machine, log: log) { machine, storages in
            for disk in disks {
                machine.configuration[.volume(of: disk.id)] = storages.rename(disk.volume, to: base(of: disk), for: machine.id)
            }
            machine.set("template", to: "1")
        }
    }

    func delete(_ machine: MachineCopy, forgets: Bool, destroysUnlistedDisks: Bool) throws(ProxmoxError) -> Work {
        let id = machine.id
        if machine.configuration[.isProtected] { throw .rejected("can't remove \(machine.label) \(id) - protection mode enabled") }
        if machine.isOn { throw .rejected(machine.kind == .container ? "unable to destroy CT \(id) - container is running" : "VM \(id) is running - destroy failed") }

        var listed = Set(([machine.configuration, machine.current] + machine.snapshots.map(\.configuration)).flatMap(\.disks).map(\.volume))
        listed.formUnion(machine.snapshots.compactMap(\.memory))
        if case .asleep(let memory) = machine.run?.state { listed.insert(memory) }
        let doomed = storages.disks(of: id).filter { destroysUnlistedDisks || listed.contains($0.id) }
        var log = doomed.map { WorkLog.removed($0.name) }
        if forgets { log.append("purging \(machine.label) \(id) from related configurations..") }
        return Work(kind: machine.taskPrefix + "destroy", subject: String(id), log: log, holds: [id: .lock("destroyed")]) { server in
            for volume in doomed { server.storages[volume.id] = nil }
            server.machines[id] = nil
        }
    }
}

nonisolated extension Configuration {
    /// What tells two machines apart from outside: the addresses of the cards, and the identifier of a virtual machine.
    mutating func takeNewAddresses(_ kind: Machine.Kind) {
        for slot in slots(of: "net") { self[.hardwareAddress(of: slot, in: kind)] = MachineCopy.newHardwareAddress() }
        if self["smbios1"] != nil { self["smbios1"] = "uuid=\(UUID().uuidString.lowercased())" }
    }

    /// Tells the system inside that it does not go on from where it was.
    mutating func renewGeneration() {
        if self["vmgenid"] != nil { self["vmgenid"] = UUID().uuidString.lowercased() }
    }

    fileprivate mutating func becomeAnother(_ kind: Machine.Kind, named name: String) {
        takeNewAddresses(kind)
        renewGeneration()
        (self["parent"], self["template"]) = (nil, nil)
        if !name.isEmpty {
            self[.name(of: kind)] = name
        } else if kind == .virtualMachine {
            self[.name(of: kind)] = "Copy-of-VM-\(self[.name(of: kind)])"
        }
    }
}
