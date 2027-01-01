// What can be set on one disk, whose slot is given: `scsi0`, `rootfs`, `mp0`.

extension Setting where Value == String {
    /// `local-lvm:vm-110-disk-1`, `none` for an empty drive, `cdrom` for that of the host, or `local-lvm:32` to ask for a new disk of 32 GiB.
    public static func volume(of slot: String) -> Setting { Setting(slot, .main, fallback: "", spelled: .text) }
    /// `cdrom` or `disk`.
    public static func media(of slot: String) -> Setting { Setting(slot, .field("media"), fallback: "disk", spelled: .text) }
    /// `raw`, `qcow2` or `vmdk`, for a new disk. Empty: that of the storage.
    public static func imageFormat(of slot: String) -> Setting { Setting(slot, .field("format"), fallback: "", spelled: .text) }
    /// A disk image copied into a new disk, whose size is then asked as `0`: `nas:import/debian.qcow2`.
    public static func importedImage(of slot: String) -> Setting { Setting(slot, .field("import-from"), fallback: "", spelled: .text) }
    /// `none`, `writethrough`, `writeback`, `unsafe`, `directsync`.
    public static func cache(of slot: String) -> Setting { Setting(slot, .field("cache"), fallback: "none", spelled: .text) }
    /// `io_uring`, `native`, `threads`. Empty: depends on the storage.
    public static func asynchronousIO(of slot: String) -> Setting { Setting(slot, .field("aio"), fallback: "", spelled: .text) }
    /// 20 characters at most.
    public static func serialNumber(of slot: String) -> Setting { Setting(slot, .field("serial"), fallback: "", spelled: .percentEncoded) }
    /// `0x5000c50015ea71aa`. On every bus but `virtio`.
    public static func worldWideName(of slot: String) -> Setting { Setting(slot, .field("wwn"), fallback: "", spelled: .text) }
    /// Who the disk says it is made by, in 8 characters at most. On the `scsi` bus.
    public static func vendorName(of slot: String) -> Setting { Setting(slot, .field("vendor"), fallback: "", spelled: .text) }
    /// 16 characters at most. On the `scsi` bus.
    public static func productName(of slot: String) -> Setting { Setting(slot, .field("product"), fallback: "", spelled: .text) }
    /// When the storage fails to write: `enospc` stops the machine if it is full, `stop` always does, `report` tells the system inside, `ignore`.
    /// Empty: `enospc`.
    public static func writeErrorAction(of slot: String) -> Setting { Setting(slot, .field("werror"), fallback: "", spelled: .text) }
    /// `report`, `stop`, `ignore`. Empty: `report`.
    public static func readErrorAction(of slot: String) -> Setting { Setting(slot, .field("rerror"), fallback: "", spelled: .text) }

    /// The folder it shows up as inside a container.
    public static func folder(of slot: String) -> Setting { Setting(slot, .field("mp"), fallback: "", spelled: .text) }
}

extension Setting where Value == Bool {
    /// Freed space goes back to the storage.
    public static func discards(_ slot: String) -> Setting {
        Setting(slot, .field("discard"), fallback: false, spelled: Spelling(read: { $0 == "on" }, write: { $0 ? "on" : "ignore" }))
    }
    /// On every bus but `virtio`.
    public static func looksLikeSSD(_ slot: String) -> Setting { Setting(slot, .field("ssd"), fallback: false, spelled: .flag) }
    /// Its own thread on the host. On the `virtio` and `scsi` buses.
    public static func hasOwnThread(_ slot: String) -> Setting { Setting(slot, .field("iothread"), fallback: false, spelled: .flag) }
    /// For a virtual machine, on the `virtio` and `scsi` buses.
    public static func isReadOnly(_ slot: String) -> Setting { Setting(slot, .field("ro"), fallback: false, spelled: .flag) }
    /// The disks of a virtual machine are unless told otherwise, the volumes of a container are not. Its root always is: there is nothing to set.
    public static func isBackedUp(_ slot: String) -> Setting { Setting(slot, .field("backup"), fallback: slot.family != "mp", spelled: .flag) }
    public static func isReplicated(_ slot: String) -> Setting { Setting(slot, .field("replicate"), fallback: true, spelled: .flag) }
    public static func hasQuotas(_ slot: String) -> Setting { Setting(slot, .field("quota"), fallback: false, spelled: .flag) }
    /// Zeros written to it take no room on the storage.
    public static func detectsZeroes(_ slot: String) -> Setting { Setting(slot, .field("detect_zeroes"), fallback: true, spelled: .flag) }
    /// What is written to it is lost when the machine stops.
    public static func forgetsWrites(_ slot: String) -> Setting { Setting(slot, .field("snapshot"), fallback: false, spelled: .flag) }
    /// The volume exists on every node.
    public static func isShared(_ slot: String) -> Setting { Setting(slot, .field("shared"), fallback: false, spelled: .flag) }
    /// Takes the owner and the rights of the folder it covers inside a container. Proxmox VE 9.1.6 and later.
    public static func keepsFolderRights(_ slot: String) -> Setting { Setting(slot, .field("keepattrs"), fallback: false, spelled: .flag) }
}

extension Setting where Value == Bool? {
    /// `nil`: as the file system wants.
    public static func hasAccessLists(_ slot: String) -> Setting { Setting(slot, .field("acl"), fallback: nil, spelled: .maybe) }
}

extension Setting where Value == [String] {
    /// `noatime`, `nodev`, `noexec`, `nosuid`, `discard`, `lazytime`.
    public static func mountOptions(of slot: String) -> Setting { Setting(slot, .field("mountoptions"), fallback: [], spelled: .list(";")) }
    /// Who owns the files, inside a container and on the disk: `u:1000:100000:1` for a user, `g:…` for a group, or `passthrough` alone.
    /// Proxmox VE 9.2 and later.
    public static func ownerMap(of slot: String) -> Setting { Setting(slot, .field("idmap"), fallback: [], spelled: .list(";")) }
}

/// What a disk is held to.
public enum DiskLimit: String, CaseIterable, Sendable {
    /// Megabytes per second.
    case reads = "mbps_rd", writes = "mbps_wr", readBursts = "mbps_rd_max", writeBursts = "mbps_wr_max"
    /// Operations per second.
    case readOperations = "iops_rd", writeOperations = "iops_wr", readOperationBursts = "iops_rd_max", writeOperationBursts = "iops_wr_max"
}

extension Setting where Value == Double? {
    /// Operations are counted whole.
    public static func limit(_ limit: DiskLimit, of slot: String) -> Setting {
        Setting(slot, .field(limit.rawValue), fallback: nil, spelled: limit.rawValue.hasPrefix("iops") ? .wholeLimit : .limit)
    }
}
