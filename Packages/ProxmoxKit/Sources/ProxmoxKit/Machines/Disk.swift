/// A disk or a drive plugged into a machine.
public struct Disk: Hashable, Sendable, Identifiable {
    /// Where it is plugged in: `rootfs`, `mp0`, `scsi0`.
    public let id: String
    /// `local-lvm:vm-109-disk-0`, a path on the host, or `none` for a drive with nothing in it.
    public let volume: String
    /// In bytes. `nil` when Proxmox does not manage it.
    public let size: Int64?
    public let use: Use

    public enum Use: Hashable, Sendable {
        case data
        /// Shows up as this folder inside a container.
        case folder(String)
        /// An installer, a cloud-init drive, or an empty one.
        case media
        /// UEFI variables.
        case firmware
        /// What a TPM remembers.
        case trustedModule
        /// Unplugged, and still taking space.
        case unused
    }

    public init(id: String, volume: String, size: Int64?, use: Use) {
        self.id = id
        self.volume = volume
        self.size = size
        self.use = use
    }

    /// `nil` for a path on the host or an empty drive.
    public var storage: String? {
        guard !volume.hasPrefix("/"), let colon = volume.firstIndex(of: ":") else { return nil }
        return String(volume[..<colon])
    }

    /// Asked for and not made yet: `local-lvm:32` for one of 32 GiB, `local-lvm:cloudinit` for a cloud-init drive.
    public var isPlanned: Bool { Self.gibibytesAsked(in: volume) != nil || volume.hasSuffix(":cloudinit") }

    /// The drive from which cloud-init reads its settings: `local-lvm:vm-110-cloudinit`.
    public var isCloudInit: Bool { Self.isCloudInit(volume) }

    /// Proxmox can only make a disk larger, never smaller.
    public var canGrow: Bool {
        guard storage != nil, size != nil, !isPlanned else { return false }
        return switch use {
        case .data, .folder: true
        case .media, .firmware, .trustedModule, .unused: false
        }
    }

    /// What it is written in, when it is a file: `nas:110/vm-110-disk-0.qcow2`. `nil` for a volume of LVM, of ZFS…, which holds it as it is.
    public var format: DiskFormat? {
        storage == nil ? nil : volume.split(separator: ".").last.flatMap { DiskFormat(rawValue: String($0)) }
    }

    fileprivate static func gibibytesAsked(in volume: String) -> Double? {
        volume.wholeMatch(of: /[^\/:\s]+:([0-9]+(?:\.[0-9]+)?)/).flatMap { Double($0.1) }
    }

    fileprivate static func isCloudInit(_ volume: String) -> Bool {
        volume.firstMatch(of: /[:\/](?:vm-[0-9]+-)?cloudinit(?:\.[a-z0-9]+)?$/) != nil
    }
}

/// What the disk of a virtual machine can be written in, on a storage made of files.
public enum DiskFormat: String, Hashable, Sendable, CaseIterable {
    /// The only one that can have snapshots there.
    case qcow2
    /// As it is, without anything around it.
    case raw
    /// That of VMware.
    case vmdk
}

extension Configuration {
    /// The buses a virtual machine's disk can be on, with how many each takes.
    public static let buses: [(name: String, count: Int)] = [("virtio", 16), ("scsi", 31), ("sata", 6), ("ide", 4)]

    /// Disks and drives, those that hold the system first, those unplugged last.
    public var disks: [Disk] {
        let families = ["mp"] + Self.buses.map(\.name) + ["efidisk", "tpmstate"]
        let plugged = (["rootfs"] + families.flatMap(slots(of:))).compactMap(disk)
        // One just plugged in again is still in the list of unused ones, until Proxmox takes it out.
        let volumes = Set(plugged.map(\.volume))
        return plugged + slots(of: "unused").compactMap(disk).filter { !volumes.contains($0.volume) }
    }

    /// `nil` when nothing is plugged in there, or when it is no place for a disk.
    public func disk(_ slot: String) -> Disk? {
        let fields = Fields(self[slot] ?? "")
        guard let volume = OptionLayout.of(slot)?.main(of: fields), let use = Disk.Use(of: volume, in: slot, fields: fields) else { return nil }
        let asked = use.isSizeChosen ? Disk.gibibytesAsked(in: volume).flatMap { Int64(exactly: ($0 * 1_073_741_824).rounded()) } : nil
        return Disk(id: slot, volume: volume, size: fields["size"].flatMap(Int64.init(proxmoxSize:)) ?? asked, use: use)
    }
}

extension Disk.Use {
    /// `nil` for the slot of something else than a disk.
    fileprivate init?(of volume: String, in slot: String, fields: Fields) {
        switch slot.family {
        case "rootfs": self = .data
        case "mp": self = .folder(fields["mp"] ?? "")
        case "efidisk": self = .firmware
        case "tpmstate": self = .trustedModule
        case "unused": self = .unused
        case let family:
            guard Configuration.buses.contains(where: { $0.name == family }) else { return nil }
            self = fields["media"] == "cdrom" || Disk.isCloudInit(volume) ? .media : .data
        }
    }

    /// Proxmox does not look at the size asked for the disk of a firmware or of a TPM.
    fileprivate var isSizeChosen: Bool { self != .firmware && self != .trustedModule }
}

extension Int64 {
    /// `32G`, `512M`, `4194304`.
    init?(proxmoxSize text: String) {
        guard let match = text.wholeMatch(of: /([0-9]+(?:\.[0-9]+)?)([KMGT]?)(?:iB)?/), let number = Double(match.1) else { return nil }
        let power = ["", "K", "M", "G", "T"].firstIndex(of: String(match.2)) ?? 0
        self.init(exactly: (number * (0..<power).reduce(1) { product, _ in product * 1024 }).rounded())
    }
}
