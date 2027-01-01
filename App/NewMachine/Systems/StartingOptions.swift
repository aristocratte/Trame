import ProxmoxKit

/// What a new machine is filled in with: what Proxmox would propose, except where that is poor for a home server. Nothing its host does not have.
nonisolated struct StartingOptions: Hashable, Sendable {
    /// Takes its disks. `nil` when none does.
    var storage: Storage?
    /// `nil` when there is none, or when nobody knows.
    var bridge: String?
    /// It may have to go on living on the processor of another host.
    var isInCluster = false
    /// The disc of drivers that lets Windows use VirtIO.
    var drivers: Volume.ID?

    func container(_ system: KnownSystem) -> Configuration {
        var options = Configuration()
        options[.cores] = 1
        options[.memory] = Int64(system.memory ?? 512) << 20
        options["rootfs"] = disk(of: 8)
        if let bridge {
            options[.cardName(of: "net0")] = "eth0"
            options[.bridge(of: "net0")] = bridge
            options[.hasFirewall("net0")] = true
            options[.address(of: "net0", in: .container)] = "dhcp"
        }
        options[.isUnprivileged] = true
        // Recent systems hang at sign-in without it.
        options[.allowsNesting] = true
        options[.consoleMode] = "shell"
        options[.timezone] = "host"
        options[.startsAtBoot] = true
        return options
    }

    /// - Parameter installer: `nil` for a machine that starts from nothing.
    func virtualMachine(_ system: KnownSystem, installer: Volume.ID?) -> Configuration {
        // Windows only knows VirtIO with the drivers beside it.
        let drivers = system.isWindows && system.hardware == .ordinary ? drivers : nil
        let hardware = drivers == nil ? system.hardware : .virtIO
        let (disk, card) = switch hardware {
        case .virtIO: ("scsi0", "virtio")
        case .ordinary: ("sata0", "e1000e")
        case .ancient: ("ide0", "rtl8139")
        }

        var options = Configuration()
        options[.system] = system.guest
        options[.processorModel] = isInCluster ? "x86-64-v2-AES" : "host"
        options[.cores] = 2
        options[.memory] = Int64(system.memory ?? 2048) << 20

        options[.diskController] = "virtio-scsi-single"
        if let volume = self.disk(of: system.isWindows ? 64 : 32) {
            options[.volume(of: disk)] = volume
            options[.discards(disk)] = true
            options[.hasOwnThread(disk)] = hardware == .virtIO
        }
        if let installer { options.load(installer, in: "ide2") }
        if let drivers { options.load(drivers, in: "ide0") }
        if let bridge {
            options[.cardModel(of: "net0")] = card
            options[.bridge(of: "net0")] = bridge
            options[.hasFirewall("net0")] = true
        }
        if system.guest == "win11" { options.fitForWindows11(storage: storage?.name) }

        options[.bootDevices] = ([disk, "ide2"] + (disk == "ide0" ? [] : ["ide0"]) + ["net0"]).filter { options[$0] != nil }
        options[.startsAtBoot] = true
        return options
    }

    /// Of that many GiB, or of what there is left.
    private func disk(of size: Int) -> String? {
        guard let storage, let room = storage.usage.map({ Int($0.free >> 30) }), room > 0 else { return nil }
        return DiskRequest(storage: storage.name, size: min(size, room)).volume
    }
}

nonisolated extension Configuration {
    fileprivate mutating func load(_ disc: Volume.ID, in drive: Disk.ID) {
        self[.volume(of: drive)] = disc
        self[.media(of: drive)] = "cdrom"
    }

    /// Its installer refuses anything less.
    fileprivate mutating func fitForWindows11(storage: String?) {
        self[.chipset] = "q35"
        self[.firmware] = "ovmf"
        guard let storage else { return }
        // Proxmox knows how large they have to be.
        let small = DiskRequest(storage: storage, size: 1).volume
        self[.volume(of: "efidisk0")] = small
        self[.firmwareDiskSize] = "4m"
        self[.hasSecureBootKeys] = true
        self[.volume(of: "tpmstate0")] = small
        self[.trustedModuleVersion] = "v2.0"
    }
}
