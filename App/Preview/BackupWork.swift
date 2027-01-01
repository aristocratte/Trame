import Foundation
import ProxmoxKit

nonisolated extension ServerCopy {
    func backUp(_ machine: MachineCopy, _ options: BackupOptions) throws(ProxmoxError) -> Work {
        try storages.check(options.storage, accepts: .backup)
        let contents = contents(of: machine)
        // What a disk holds shrinks by about a third.
        let held = contents.values.reduce(0, +)
        let size = options.compression == .none ? held : held * 2 / 3
        let start = Date.now
        let archive = VolumeCopy(
            id: "\(options.storage):backup/\(machine.fileName(ofBackupAt: start, options.compression))", kind: .backup, size: size, content: size,
            createdAt: start, machine: machine.id, notes: options.notes.isEmpty ? nil : options.notes, isProtected: options.isProtected,
            backup: .init(configuration: machine.current, contents: contents)
        )
        let fits = size <= storages.freeSpace(on: options.storage)
        let log = machine.log(of: archive, holding: Set(contents.keys), options, fits: fits)
        guard fits else { return .failing("vzdump", on: machine, because: "job errors", log: log) }
        // The whole of a disk is read, but only the files of a container.
        let read = machine.kind == .container ? held : machine.current.volumes.compactMap(\.size).reduce(0, +)
        return Work("vzdump", on: machine, seconds: Work.seconds(toCopy: read), lock: "backup", log: log) { machine, storages in
            storages[archive.id] = archive
            // It has been off for the whole copy.
            if options.mode == .stop, machine.isOn {
                machine.turnOff(&storages)
                machine.start()
            }
        }
    }

    /// What each disk holds, but for those that are left out of backups.
    private func contents(of machine: MachineCopy) -> [Disk.ID: Int64] {
        let current = machine.current
        let included = current.volumes.filter { $0.id == "rootfs" || current[.isBackedUp($0.id)] }
        return Dictionary(uniqueKeysWithValues: included.map { ($0.id, storages[$0.volume]?.content ?? 0) })
    }

    func restore(_ id: Volume.ID, onto machine: MachineCopy) throws(ProxmoxError) -> Work {
        let held = try content(of: id, from: machine)
        let isContainer = machine.kind == .container
        if machine.configuration[.isProtected] { throw .rejected("unable to restore \(machine.label) \(machine.id) - protection mode enabled") }
        if machine.isOn { throw .rejected(isContainer ? "can't overwrite running container" : "unable to restore VM \(machine.id) - vm is running") }

        let restored = held.backup.configuration
        return Work(
            machine.taskPrefix + "restore", on: machine, seconds: held.seconds, lock: "create", log: held.log(restoring: restored)
        ) { (machine, storages) throws(ProxmoxError) in
            // Its disks are made again. A virtual machine keeps those the backup knows nothing of, unplugged.
            let slots = Set(restored.disks.map(\.id))
            for disk in machine.configuration.disks where storages[disk.volume]?.machine == machine.id && (isContainer || slots.contains(disk.id)) { storages[disk.volume] = nil }
            for memory in machine.snapshots.compactMap(\.memory) { storages[memory] = nil }
            machine.snapshots = []
            machine.configuration = try storages.write(held.backup, for: machine.id, as: machine.diskKind)
            machine.keepUnplugged(storages.disks(of: machine.id).map(\.id), on: &storages)
        }
    }

    /// The new machine is there from the start, empty and locked until its disks are written.
    mutating func restore(_ backup: Volume.ID, beside machine: MachineCopy, as id: Machine.ID, keepsAddresses: Bool) throws(ProxmoxError) -> Work {
        let held = try content(of: backup, from: machine)
        try checkIsFree(id, for: machine.kind, to: "restore")

        var storages = storages
        var configuration = try storages.write(held.backup, for: id, as: machine.diskKind)
        if !keepsAddresses { configuration.takeNewAddresses(machine.kind) }
        configuration.renewGeneration()

        let undo = add(MachineCopy(id: id, kind: machine.kind, configuration: Configuration()), on: storages)
        return Work(
            kind: machine.taskPrefix + "restore", subject: String(id), seconds: held.seconds, log: held.log(restoring: configuration), holds: [id: .lock("create")],
            finish: { [configuration] server in server.machines[id]?.configuration = configuration }, undo: undo
        )
    }

    /// What a backup gives back. Nobody looked inside those of the server: the machine then lends its settings of today, and what its disks hold.
    private func content(of id: Volume.ID, from machine: MachineCopy) throws(ProxmoxError) -> HeldMachine {
        guard let archive = storages[id], archive.kind == .backup else { throw .rejected("volume '\(id)' does not exist") }
        let backup = archive.backup ?? .init(configuration: machine.configuration, contents: contents(of: machine))
        return HeldMachine(
            archive: archive, kind: machine.kind, backup: .init(configuration: backup.configuration.asBackedUp, contents: backup.contents), isGuessed: archive.backup == nil
        )
    }

    /// The configuration file inside a backup.
    func configurationFile(in id: Volume.ID) throws(ProxmoxError) -> String {
        guard let archive = storages[id] else { throw .rejected("volume '\(id)' does not exist") }
        guard let backup = archive.backup else { throw .rejected("Ce relevé ne dit pas ce que contient cette sauvegarde.") }
        let configuration = backup.configuration.asBackedUp
        guard archive.name.contains("vzdump-qemu-") else { return configuration.fileText }
        // Which part of the archive goes to which disk.
        let map = configuration.volumes.map { "#qmdump#map:\($0.id):drive-\($0.id):\($0.storage ?? ""):raw:\n" }
        return configuration.fileText + map.joined()
    }
}

nonisolated extension MachineCopy {
    /// One the server does not know any more. Nobody looked inside its backup either: it comes back as an ordinary one.
    static func forgotten(_ machine: Machine) -> MachineCopy {
        let volume = "local-lvm:vm-\(machine.id)-disk-0,size=8G"
        let options = machine.kind == .container
            ? ["hostname": machine.name, "cores": "2", "memory": "2048", "ostype": "debian", "rootfs": volume, "net0": "name=eth0,bridge=vmbr0,ip=dhcp,type=veth"]
            : ["name": machine.name, "cores": "2", "memory": "2048", "ostype": "l26", "scsi0": volume, "boot": "order=scsi0", "net0": "virtio=BC:24:11:0A:0B:0C,bridge=vmbr0"]
        return MachineCopy(id: machine.id, kind: machine.kind, configuration: Configuration(options))
    }
}

/// A machine as a backup holds it.
private nonisolated struct HeldMachine {
    let archive: VolumeCopy
    let kind: Machine.Kind
    let backup: VolumeCopy.BackupCopy
    /// Whether it is only what the machine is today.
    let isGuessed: Bool

    /// The whole of a disk is written, but only the files of a container.
    var seconds: Double {
        Work.seconds(toCopy: kind == .container ? backup.contents.values.reduce(0, +) : backup.configuration.volumes.compactMap(\.size).reduce(0, +))
    }

    /// - Parameter configuration: what comes out, with the disks it is written on.
    func log(restoring configuration: Configuration) -> [String] {
        let file = VolumeCopy.path(of: archive.id)
        var log = isGuessed ? ["Ce relevé ne dit pas ce que contient cette sauvegarde : la configuration actuelle est reprise."] : []
        switch kind {
        case .container:
            log.append("recovering backed-up configuration from '\(archive.id)'")
            log += configuration.volumes.flatMap { [WorkLog.created($0.volumeName)] + WorkLog.formatted($0.size ?? 0) }
            log += ["restoring '\(archive.id)' now..", "extracting archive '\(file)'", "merging backed-up and given configuration.."]
        case .virtualMachine:
            log.append("restore vma archive: \(file)")
            log += configuration.volumes.flatMap { [WorkLog.created($0.volumeName), "new volume ID is '\($0.volume)'"] }
            log += WorkLog.progress(through: configuration.volumes.compactMap(\.size).reduce(0, +)) { "progress \($0)% (read \($1) bytes)" }
            log.append("rescan volumes...")
        }
        return log
    }
}

nonisolated extension StorageCopies {
    /// Makes the disks a backup speaks of, each on the storage it was on, and says how the machine is set up with them.
    fileprivate mutating func write(_ backup: VolumeCopy.BackupCopy, for machine: Machine.ID, as kind: Volume.Kind) throws(ProxmoxError) -> Configuration {
        var configuration = backup.configuration
        for disk in backup.configuration.disks where disk.isCloudInit || backup.configuration.volumes.contains(disk) {
            let made = try allocate(
                kind, of: disk.size ?? 4 << 20, holding: backup.contents[disk.id] ?? 0, for: machine, on: disk.storage ?? "",
                named: disk.isCloudInit ? "vm-\(machine)-cloudinit" : nil
            )
            configuration[.volume(of: disk.id)] = made.id
        }
        return configuration
    }
}

nonisolated extension MachineCopy {
    /// `vzdump-lxc-109-2026_12_28-12_04_33.tar.zst`
    fileprivate func fileName(ofBackupAt date: Date, _ compression: BackupOptions.Compression) -> String {
        let ending = switch compression {
        case .zstd: ".zst"
        case .lzo: ".lzo"
        case .gzip: ".gz"
        case .none: ""
        }
        let stamp = date.formatted(.serverTime).replacing(/[-:]/, with: "_").replacing(" ", with: "-")
        return "vzdump-\(kind.rawValue)-\(id)-\(stamp).\(kind == .container ? "tar" : "vma")\(ending)"
    }

    fileprivate func log(of archive: VolumeCopy, holding included: Set<Disk.ID>, _ options: BackupOptions, fits: Bool) -> [String] {
        var log: [String] = []
        func say(_ lines: String...) { log += lines.map { "INFO: \($0)" } }

        say(
            "starting new backup job: vzdump \(id) --mode \(options.mode.rawValue) --storage \(options.storage) --compress \(options.compression.rawValue)",
            "Starting Backup of VM \(id) (\(kind.rawValue))", "Backup started at \(archive.createdAt.formatted(.serverTime))",
            "status = \(isOn ? "running" : "stopped")", "\(label) Name: \(current[.name(of: kind)])"
        )
        for disk in current.volumes { say(disk.line(isIncluded: included.contains(disk.id), in: kind)) }
        say("backup mode: \(options.mode.rawValue)", "ionice priority: 7")
        let restarts = options.mode == .stop && isOn
        if restarts { say("stopping virtual guest") }
        // Of the disks of a container, so that its files stay as they are while they are copied.
        let snapshots = kind == .container && isOn && options.mode == .snapshot ? current.volumes.filter { included.contains($0.id) }.map { "snap_\($0.volumeName)_vzdump" } : []
        if !snapshots.isEmpty { say("create storage snapshot 'vzdump'") }
        log += snapshots.map(WorkLog.created)
        say("creating vzdump archive '\(VolumeCopy.path(of: archive.id))'")
        guard fits else { return log + ["ERROR: Backup of VM \(id) failed - No space left on device", "INFO: Backup job finished with errors"] }

        if kind == .virtualMachine {
            let whole = current.volumes.filter { included.contains($0.id) }.compactMap(\.size).reduce(0, +)
            log += WorkLog.progress(through: whole) { String(format: "INFO: %3d%% (%@ of %@)", $0, $1.binaryText, whole.binaryText) }
        }
        say(String(format: "archive file size: %.2fGB", Double(archive.size) / 1_073_741_824))
        if archive.notes != nil { say("adding notes to backup") }
        if archive.isProtected { say("marking backup as protected") }
        if !snapshots.isEmpty { say("cleanup temporary 'vzdump' snapshot") }
        log += snapshots.map(WorkLog.removed)
        if restarts { say("restarting vm") }
        say("Finished Backup of VM \(id)", "Backup job finished successfully")
        return log
    }
}

nonisolated extension FormatStyle where Self == Date.ISO8601FormatStyle {
    /// `2026-12-28 12:04:33`
    static var serverTime: Date.ISO8601FormatStyle {
        Date.ISO8601FormatStyle(dateTimeSeparator: .space, timeZone: .current).year().month().day().time(includingFractionalSeconds: false)
    }
}

nonisolated extension Configuration {
    /// Without what is about the machine it was taken from rather than about its setup.
    fileprivate var asBackedUp: Configuration {
        var configuration = self
        for option in ["parent", "template"] + slots(of: "unused") { configuration[option] = nil }
        return configuration
    }
}

nonisolated extension Disk {
    /// What a backup says about it.
    fileprivate func line(isIncluded: Bool, in kind: Machine.Kind) -> String {
        let folder = if case .folder(let folder) = use { folder } else { "/" }
        return switch (kind, isIncluded) {
        case (.container, true): "including mount point \(id) ('\(folder)') in backup"
        case (.container, false): "excluding volume mount point \(id) ('\(folder)') from backup (disabled)"
        case (.virtualMachine, true): "include disk '\(id)' '\(volume)' \(size?.proxmoxSize ?? "")"
        case (.virtualMachine, false): "exclude disk '\(id)' '\(volume)' (backup=no)"
        }
    }
}
