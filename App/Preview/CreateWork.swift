import Foundation
import ProxmoxKit

nonisolated extension ServerCopy {
    /// The new machine is there from the start, empty and locked until it is made. What is wrong with the order as it is written is said at once, the rest makes the job fail.
    mutating func create(_ order: MachineOrder) throws(ProxmoxError) -> Work {
        let (id, kind) = (order.id, order.kind)
        let change = ConfigurationChange(from: Configuration(), to: order.configuration)
        try check(order, change)

        var making = MadeMachine(of: order, on: storages)
        var failure: ProxmoxError?
        do { try making.make(change) } catch {
            if error.isAboutParameters { throw error }
            failure = error
        }
        var work = Work(
            kind: making.machine.taskPrefix + "create", subject: String(id), seconds: making.seconds, log: making.log(after: failure), holds: [id: .lock("create")],
            failurePrefix: "unable to create \(making.machine.label) \(id) - ", undo: add(MachineCopy(id: id, kind: kind, configuration: Configuration()), on: making.storages)
        )
        work.finish = { [failure, made = making.machine.configuration] (server) throws(ProxmoxError) in
            if let failure { throw failure }
            server.machines[id]?.configuration = made
        }
        if order.startsAfter { work.next = { (server) throws(ProxmoxError) in try server.power(.start, of: server.machine(id, kind)) } }
        return work
    }

    /// What Proxmox looks at before it starts anything.
    private func check(_ order: MachineOrder, _ change: ConfigurationChange) throws(ProxmoxError) {
        var faults = ProxmoxCatalog.faults(in: change, for: order.kind)
        faults["vmid"] = ProxmoxCatalog.fault(inNumber: order.id)
        guard case .container(let template, let access) = order.base else {
            if !faults.isEmpty { throw .invalid(faults) }
            return try checkIsFree(order.id, for: order.kind, to: "create")
        }

        if let password = access.password, password.count < RootAccess.shortestPassword {
            faults["password"] = "value must be at least \(RootAccess.shortestPassword) characters long"
        }
        if !faults.isEmpty { throw .invalid(faults) }
        try checkIsFree(order.id, for: order.kind, to: "create")
        if !access.keys.allSatisfy({ PublicKey($0) != nil }) { throw .rejected("SSH public key validation error") }
        if !template.contains(":vztmpl/") { throw .rejected("unable to use volume \(template) - content type needs to be 'vztmpl'") }
        let volumes = order.configuration.disks
        if order.configuration["rootfs"] == nil, !volumes.isEmpty { throw .rejected("mount points configured, but 'rootfs' not set - aborting") }
        // Without a root, it would be on the first storage Proxmox comes with.
        for storage in volumes.isEmpty ? ["local"] : volumes.compactMap(\.storage) {
            do { try storages.check(storage, accepts: .containerDisk) } catch {
                throw storages.all.contains { $0.name == storage } ? .invalid("storage", "storage '\(storage)' does not support container directories") : error
            }
        }
    }
}

/// A machine being made: its options as they will be written, and its disks.
private nonisolated struct MadeMachine {
    private let order: MachineOrder
    private(set) var machine: MachineCopy
    private(set) var storages: StorageCopies
    private(set) var seconds = 2.0
    /// What is said once the disks are there.
    private var said: [String] = []

    init(of order: MachineOrder, on storages: StorageCopies) {
        self.order = order
        machine = MachineCopy(id: order.id, kind: order.kind, configuration: Configuration())
        self.storages = storages
    }

    /// Whatever it had done stays done when it throws.
    mutating func make(_ change: ConfigurationChange) throws(ProxmoxError) {
        try machine.write(change, on: &storages)
        switch order.base {
        case .container(let template, _):
            if machine.configuration["rootfs"] == nil { try machine.write(ConfigurationChange(from: Configuration(), to: Configuration(["rootfs": "local:4"])), on: &storages) }
            try unpack(template)
        case .virtualMachine:
            identify()
            if order.startsAfter { said.append("Execute autostart") }
        }
    }

    /// When it has failed, what was made goes away.
    func log(after failure: ProxmoxError?) -> [String] {
        let made = machine.configuration.disks.filter { storages[$0.volume]?.machine == machine.id }
        let ordered = machine.kind == .container ? made : made.sorted { $0.id < $1.id }
        return ordered.flatMap(lines) + said + (failure == nil ? [] : ordered.map { WorkLog.removed($0.volumeName) })
    }

    private func lines(about disk: Disk) -> [String] {
        let created = [WorkLog.created(disk.volumeName)]
        if machine.kind == .container { return created + WorkLog.formatted(disk.size ?? 0) }
        // The variables of a firmware are copied from those it comes with.
        let copied = disk.use == .firmware ? ["transferred 0.0 B of 528.0 KiB (0.00%)", "transferred 528.0 KiB of 528.0 KiB (100.00%)"] : []
        return created + copied + ["\(disk.id): successfully created disk '\(machine.configuration[disk.id] ?? "")'"]
    }

    // A container

    private mutating func unpack(_ template: Volume.ID) throws(ProxmoxError) {
        guard let archive = storages[template] else { throw .rejected("volume '\(template)' does not exist") }
        let path = VolumeCopy.path(of: template)
        said.append("extracting archive '\(path)'")
        // About four times larger once it is out, in blocks of 10 KiB.
        let content = archive.size / 2560 * 10240
        seconds = 2 + min(3, Double(content) / 1_000_000_000)
        let root = machine.configuration.disk("rootfs")
        guard let root, content <= min(root.size ?? 0, storages.freeSpace(on: root.storage ?? "")) else {
            said += ["tar: ./usr/lib/locale/locale-archive: Cannot write: No space left on device", "tar: Exiting with failure status due to previous errors"]
            throw .rejected("command '\(WorkLog.extraction(of: path, for: machine.id, isUnprivileged: order.configuration[.isUnprivileged]))' failed: exit code 2")
        }
        storages[root.volume]?.content = content

        let system = TemplateCatalog.systemType(of: String(path.split(separator: "/").last ?? ""))
        fill([
            "arch": "amd64", "hostname": "CT\(machine.id)", "memory": "512", "ostype": system, "swap": "512",
            "unprivileged": order.configuration[.isUnprivileged] ? "1" : nil,
        ])
        said += ["Total bytes read: \(content) (\(content >> 20)MiB, 333MiB/s)", "Detected container architecture: amd64"]
        // It comes without a way in from the network.
        if system != "alpine" { said += WorkLog.hostKeys(for: machine.configuration[.name(of: .container)]) }
    }

    // A virtual machine

    private mutating func identify() {
        if order.configuration[.system].hasPrefix("w"), let chipset = ProxmoxCatalog.pinned(order.configuration[.chipset]) {
            machine.configuration[.chipset] = chipset
            said.append("pinning machine type to '\(chipset)' for Windows guest OS")
        }
        // An order without a device is taken for no order at all.
        if machine.configuration["boot"] == "" { machine.configuration["boot"] = nil }
        fill([
            "boot": machine.configuration.usualBootOrder, "meta": "creation-qemu=9.2.0,ctime=\(Int(Date.now.timeIntervalSince1970))",
            "smbios1": "uuid=\(UUID().uuidString.lowercased())", "vmgenid": UUID().uuidString.lowercased(),
        ])
    }

    /// What Proxmox writes of its own when it has not been told.
    private mutating func fill(_ usual: [String: String?]) {
        for (option, value) in usual where machine.configuration[option] == nil { machine.configuration[option] = value }
    }
}

nonisolated extension Configuration {
    /// The first disk, the first drive and the first card: `order=scsi0;ide2;net0`.
    fileprivate var usualBootOrder: String {
        let disks = ["ide", "scsi", "virtio", "sata"].flatMap(slots(of:)).compactMap(disk)
        let devices = [disks.first { $0.use == .data }?.id, disks.first { $0.use == .media }?.id, slots(of: "net").first].compactMap(\.self)
        return devices.isEmpty ? "" : "order=\(devices.joined(separator: ";"))"
    }
}

nonisolated extension ProxmoxError {
    /// Whether the call was turned down as it was written, before anything was tried.
    fileprivate var isAboutParameters: Bool {
        if case .rejected(let reason) = self { reason.hasPrefix("Parameter verification failed.") } else { true }
    }
}

nonisolated extension WorkLog {
    /// What Proxmox runs to unpack a template: it is told as a whole when it fails.
    fileprivate static func extraction(of path: String, for machine: Machine.ID, isUnprivileged: Bool) -> String {
        let compression = ["gz": "-z", "bz2": "-j", "xz": "-J", "zst": "--zstd"][String(path.split(separator: ".").last ?? "")] ?? "--zstd"
        return (isUnprivileged ? "lxc-usernsexec -m u:0:100000:65536 -m g:0:100000:65536 -- " : "")
            + "tar xpf - \(compression) --totals --one-file-system -p --sparse --numeric-owner --acls --xattrs '--xattrs-include=user.*' "
            + "'--xattrs-include=security.capability' '--warning=no-file-ignored' '--warning=no-xattr-write' -C /var/lib/lxc/\(machine)/rootfs "
            + "--skip-old-files --anchored --exclude './dev/*'"
    }

    /// What tells the container from another to those who come in with SSH.
    fileprivate static func hostKeys(for name: String) -> [String] {
        ["rsa", "ecdsa", "ed25519"].flatMap { kind in
            let print = Data((0..<32).map { _ in UInt8.random(in: 0...255) }).base64EncodedString().dropLast()
            return ["Creating SSH host key 'ssh_host_\(kind)_key' - this may take some time ...", "done: SHA256:\(print) root@\(name.prefix { $0 != "." })"]
        }
    }
}
