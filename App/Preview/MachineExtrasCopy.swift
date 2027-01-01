import Foundation
import ProxmoxKit

// What the copy does with the options that few people touch, and what it says of the inside of its machines.

nonisolated extension ServerCopy {
    /// Nobody is inside a virtual machine whose disks hold nothing: it does not hear that it has to stop.
    private func isEmpty(_ machine: MachineCopy) -> Bool {
        machine.kind == .virtualMachine && machine.current.volumes.allSatisfy { storages[$0.volume]?.content ?? 0 == 0 }
    }

    func shutDown(_ machine: MachineCopy, on terms: ShutdownTerms) throws(ProxmoxError) -> Work {
        let usual = try power(.shutdown, of: machine)
        guard isEmpty(machine) else { return usual }
        // Nobody wants to wait as long as he says for a copy.
        return Work(usual.kind, on: machine, seconds: min(5, Double(terms.delay ?? 60)), log: terms.cutsPower ? ["VM still running - terminating now with SIGTERM"] : []) {
            (machine, storages) throws(ProxmoxError) in
            guard terms.cutsPower else { throw .rejected("VM quit/powerdown failed - got timeout") }
            machine.turnOff(&storages)
        }
    }

    func convert(_ slot: Disk.ID, of machine: MachineCopy, to format: DiskFormat, on storage: String, deletesOriginal: Bool) throws(ProxmoxError) -> Work {
        guard let disk = machine.current.disk(slot), let volume = storages[disk.volume] else { throw .rejected("disk '\(slot)' does not exist") }
        if disk.use == .media { throw .rejected("you can't move a cdrom") }
        if disk.storage == storage, disk.format == format { throw .rejected("you can't move to the same storage with same format") }
        if deletesOriginal, machine.isKept(volume.id) { throw .rejected("you can't move a disk with snapshots and delete the source") }
        try storages.check(storage, accepts: volume.kind)
        let file = "\(storages.freeName(for: machine.id, on: storage)).\(format.rawValue)"
        let log = ["create full clone of drive \(slot) (\(volume.id))", "Formatting '\(VolumeCopy.path(of: "\(storage):\(file)"))', fmt=\(format.rawValue) size=\(volume.size)"]
        return Work("qmmove", on: machine, seconds: Work.seconds(toCopy: volume.size), log: log + WorkLog.transfer(of: volume.size)) { (machine, storages) throws(ProxmoxError) in
            let copy = try storages.allocate(volume.kind, of: volume.size, holding: volume.content, for: machine.id, on: storage, named: file)
            machine.rewriteDisk(on: volume.id) { $0.main = copy.id }
            if deletesOriginal { storages[volume.id] = nil } else { machine.keepUnplugged([volume.id], on: &storages) }
        }
    }

    mutating func restore(_ backup: Volume.ID, to target: RestoreTarget, from machine: MachineCopy, with changes: RestoreChanges) throws(ProxmoxError) -> Work {
        guard let archive = storages[backup] else { throw .rejected("volume '\(backup)' does not exist") }
        if changes.startsMeanwhile { throw .rejected("live-restore is only compatible with backup images from a Proxmox Backup Server") }
        // Nobody looked inside those of the server: the machine then lends its settings of today.
        let contents = machine.configuration.volumes.map { ($0.id, storages[$0.volume]?.content ?? 0) }
        let held = archive.backup ?? .init(configuration: machine.configuration, contents: Dictionary(uniqueKeysWithValues: contents))
        // A backup is read when the job starts. For that long, it says what was asked for.
        var altered = archive
        altered.backup = .init(configuration: changes.applied(to: held.configuration, machine.kind), contents: held.contents)
        storages[backup] = altered
        defer { storages[backup] = archive }
        return switch target {
        case .sameMachine: try restore(backup, onto: machine)
        case .newMachine(let id, let keepsAddresses): try restore(backup, beside: machine, as: id, keepsAddresses: keepsAddresses)
        }
    }
}

private nonisolated extension RestoreChanges {
    func applied(to held: Configuration, _ kind: Machine.Kind) -> Configuration {
        var configuration = held
        if let storage {
            for disk in held.carriedVolumes { configuration[.volume(of: disk.id)] = "\(storage):\(disk.volumeName)" }
        }
        if let name { configuration[.name(of: kind)] = name }
        if let cores { configuration[.cores] = cores }
        if let sockets { configuration[.sockets] = sockets }
        if let memory { configuration[.memory] = memory }
        if let isUnprivileged { configuration["unprivileged"] = isUnprivileged ? "1" : nil }
        return configuration
    }
}

extension RecordedLink: MachineExtrasLink {
    func guestReport(of machine: Machine) throws(ProxmoxError) -> GuestReport? {
        let copy = try server.machine(machine.id, machine.kind)
        guard case .running = machine.state, copy.isOn else { return nil }
        var report = GuestReport()
        if copy.kind == .container {
            let total = copy.current[.swap]
            // The one of 109 was read. The others were never asked.
            report.swap = total > 0 ? Usage(used: copy.id == 109 && copy.wasMeasured ? 196_755_456 : 0, total: total) : nil
            return report
        }
        // Nobody asked the agent of the server either: this is what one usually says of such a machine.
        guard copy.current[.usesGuestAgent], let disk = copy.current.volumes.first(where: { $0.use == .data }), let held = server.storages[disk.volume], held.content > 0
        else { return nil }
        (report.system, report.kernel) = ("Debian GNU/Linux 13 (trixie)", "6.12.57+deb13-cloud-amd64")
        report.fileSystems = [
            .init(path: "/", kind: "ext4", usage: Usage(used: held.content, total: held.size / 100 * 98)),
            .init(path: "/boot/efi", kind: "vfat", usage: Usage(used: 9_015_296, total: 129_718_272)),
        ]
        report.sessions = [.init(user: "debian", since: RecordedServer.date.addingTimeInterval(-7200))]
        return report
    }

    /// What is plugged into the server, or read from one of its storages, stays there.
    func outlook(of machine: Machine) throws(ProxmoxError) -> MigrationOutlook? {
        let current = try server.machine(machine.id, machine.kind).current
        guard machine.kind == .virtualMachine else { return nil }
        var outlook = MigrationOutlook()
        outlook.devices = current.slots(of: "hostpci") + current.slots(of: "usb")
        outlook.disc = current.disks.first { $0.use == .media && $0.storage != nil && !$0.isCloudInit }?.volume
        return outlook
    }

    /// Knows a few commands, and says so of the others as QEMU does.
    func monitor(_ command: String, of machine: Machine) throws(ProxmoxError) -> String {
        var copy = try server.machine(machine.id, machine.kind)
        guard copy.isOn else { return "ERROR: VM \(copy.id) not running" }
        defer { server.machines[copy.id] = copy }
        let isPaused = if case .paused = copy.run?.state { true } else { false }
        switch command {
        case "info status": return "VM status: \(isPaused ? "paused" : "running")"
        case "info block":
            return copy.current.disks.filter { $0.use != .unused }.map { disk in
                "drive-\(disk.id): \(disk.storage == "local-lvm" ? "/dev/pve/\(disk.volumeName) (raw)" : disk.volume)\n    Attached to:      \(disk.id)\n    Cache mode:       writeback, direct"
            }.joined(separator: "\n\n")
        case "info network":
            return copy.current.networkCards(in: copy.kind).enumerated().map { index, card in
                "\(card.id): index=0,type=nic,model=virtio-net-pci,macaddr=\(card.hardwareAddress?.lowercased() ?? "")\n \\ \(card.id): index=0,type=tap,ifname=tap\(copy.id)i\(index),script=/var/lib/qemu-server/pve-bridge"
            }.joined(separator: "\n")
        case "info cpus":
            return (0..<copy.current[.sockets] * (copy.current[.cores] ?? 1)).map { "\($0 == 0 ? "*" : " ") CPU #\($0): thread_id=\(2391 + $0)" }.joined(separator: "\n")
        case "help":
            return "cont|c  -- resume emulation\nhelp|? [cmd] -- show the help\ninfo [subcommand] -- show various information about the system state\nquit|q  -- quit the emulator\nstop|s  -- stop emulation\nsystem_powerdown  -- send system power down event\nsystem_reset  -- reset the system"
        case "stop", "s": copy.run?.state = .paused
        case "cont", "c": copy.run?.state = .going
        case "quit", "q", "system_powerdown": copy.turnOff(&server.storages)
        case "system_reset": break
        default: return "unknown command: '\(command.prefix { $0 != " " })'"
        }
        return ""
    }
}
