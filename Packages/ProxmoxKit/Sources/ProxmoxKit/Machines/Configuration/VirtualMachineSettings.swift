// What only virtual machines have.

extension Setting where Value == Int {
    public static var sockets: Setting { Setting("sockets", fallback: 1, spelled: .count) }
    /// Weight when the host takes memory back from its machines, up to 50000. `0`: it never does from this one.
    public static var memoryShares: Setting { Setting("shares", fallback: 1000, spelled: .count) }
}

extension Setting where Value == Int? {
    /// Of all its cores, how many are plugged in when it starts. `nil`: all of them.
    public static var pluggedProcessors: Setting { Setting("vcpus", fallback: nil, spelled: .maybe) }
    /// In MiB, 4 to 512.
    public static var displayMemory: Setting { Setting("vga", .field("memory"), fallback: nil, spelled: .maybe) }
}

extension Setting where Value == Int64? {
    /// What the host may squeeze it down to, in bytes. `nil`: it always has all its memory. `0`: it has no balloon device at all.
    public static var minimumMemory: Setting { Setting("balloon", fallback: nil, spelled: .mebibytes) }
}

extension Setting where Value == Bool? {
    /// The clock runs on local time. `nil`: only for Windows.
    public static var usesLocalTime: Setting { Setting("localtime", fallback: nil, spelled: .maybe) }
}

extension Setting where Value == Bool {
    public static var hasNUMA: Setting { Setting("numa", fallback: false, spelled: .flag) }
    /// Identical pages of several machines are kept once. Proxmox VE 9.1 and later: before, it cannot be turned off for one machine.
    public static var mergesMemory: Setting { Setting("allow-ksm", fallback: true, spelled: .flag) }
    public static var keepsHugePages: Setting { Setting("keephugepages", fallback: false, spelled: .flag) }
    /// Hides from the system inside that it runs in a virtual machine.
    public static var hidesHypervisor: Setting { Setting("cpu", .field("hidden"), fallback: false, spelled: .flag) }

    /// A pointer that follows the mouse in the console.
    public static var hasTablet: Setting { Setting("tablet", fallback: true, spelled: .flag) }
    public static var hasACPI: Setting { Setting("acpi", fallback: true, spelled: .flag) }
    public static var usesKVM: Setting { Setting("kvm", fallback: true, spelled: .flag) }
    /// Waits for `c` in the monitor.
    public static var startsFrozen: Setting { Setting("freeze", fallback: false, spelled: .flag) }
    /// Off: it stops instead of rebooting.
    public static var mayReboot: Setting { Setting("reboot", fallback: true, spelled: .flag) }
    public static var fixesTimeDrift: Setting { Setting("tdf", fallback: false, spelled: .flag) }

    public static var usesGuestAgent: Setting { Setting("agent", .main, fallback: false, spelled: .flag) }
    /// Gives freed space back to the storage after a disk has been moved or the machine migrated.
    public static var trimsClonedDisks: Setting { Setting("agent", .field("fstrim_cloned_disks"), fallback: false, spelled: .flag) }
    /// Written under its first name, the only one every version takes. From Proxmox VE 9.2 on, it also holds for snapshots and clones.
    public static var freezesForBackup: Setting {
        Setting("agent", .field("freeze-fs-on-backup", also: ["freeze-fs", "guest-fsfreeze"]), fallback: true, spelled: .flag)
    }
    /// Sets the clock again after a pause, a migration or a restored snapshot. Proxmox VE 9.3 and later.
    public static var setsClockOnResume: Setting { Setting("agent", .field("sync-time-on-resume"), fallback: false, spelled: .flag) }

    public static var sharesFoldersOverSpice: Setting { Setting("spice_enhancements", .field("foldersharing"), fallback: false, spelled: .flag) }
    public static var upgradesAtFirstBoot: Setting { Setting("ciupgrade", fallback: true, spelled: .flag) }
}

extension Setting where Value == String {
    /// `host`, `x86-64-v2-AES`…
    public static var processorModel: Setting { Setting("cpu", .main, fallback: "kvm64", spelled: .text) }
    /// The host's threads it may run on: `0,5,8-11`. Empty: any.
    public static var processorAffinity: Setting { Setting("affinity", fallback: "", spelled: .text) }
    /// `any`, `2` or `1024` MiB. Empty: ordinary pages.
    public static var hugePages: Setting { Setting("hugepages", fallback: "", spelled: .text) }

    /// `seabios` or `ovmf`.
    public static var firmware: Setting { Setting("bios", fallback: "seabios", spelled: .text) }
    /// `q35`, `pc-q35-9.0`… Empty: the latest i440fx.
    public static var chipset: Setting { Setting("machine", .main, fallback: "", spelled: .text) }
    /// `intel`, with the q35 chipset only, or `virtio`. Empty: none.
    public static var virtualIOMMU: Setting { Setting("machine", .field("viommu"), fallback: "", spelled: .text) }
    /// `virtio-scsi-single`, `virtio-scsi-pci`, `lsi`, `lsi53c810`, `megasas`, `pvscsi`.
    public static var diskController: Setting { Setting("scsihw", fallback: "lsi", spelled: .text) }

    /// `std`, `virtio`, `virtio-gl`, `qxl`…`qxl4`, `vmware`, `cirrus`, `serial0`…`serial3`, `none`.
    public static var display: Setting { Setting("vga", .main, fallback: "std", spelled: .text) }
    /// `vnc`. Empty: SPICE's own.
    public static var displayClipboard: Setting { Setting("vga", .field("clipboard"), fallback: "", spelled: .text) }
    /// `off`, `all`, `filter`.
    public static var spiceVideoStreaming: Setting { Setting("spice_enhancements", .field("videostreaming"), fallback: "off", spelled: .text) }
    /// Empty: the one of the client.
    public static var keyboard: Setting { Setting("keyboard", fallback: "", spelled: .text) }

    /// `virtio` or `isa`.
    public static var guestAgentChannel: Setting { Setting("agent", .field("type"), fallback: "virtio", spelled: .text) }
    /// `now`, `2006-06-17` or `2006-06-17T16:01:21`.
    public static var clockStart: Setting { Setting("startdate", fallback: "now", spelled: .text) }
    /// Where its memory goes when it hibernates. Empty: Proxmox chooses.
    public static var stateStorage: Setting { Setting("vmstatestorage", fallback: "", spelled: .text) }
    /// Raw arguments for KVM.
    public static var extraArguments: Setting { Setting("args", fallback: "", spelled: .text) }
}

extension Setting where Value == [String] {
    /// `+aes`, `-pcid`
    public static var processorFlags: Setting { Setting("cpu", .field("flags"), fallback: [], spelled: .list(";")) }
    /// What can be added while it runs: `network`, `disk`, `usb`, `memory`, `cpu`, `cloudinit`.
    public static var hotplug: Setting { Setting("hotplug", fallback: ["network", "disk", "usb"], spelled: .hotplug) }
}

extension Spelling where Value == [String] {
    /// `0` is nothing, `1` the usual. Always in the same order: the order says nothing.
    fileprivate static let hotplug = Spelling(
        read: { text in
            switch text {
            case "0": []
            case "1": ["network", "disk", "usb"]
            default: sorted(list(",").read(text) ?? [])
            }
        },
        write: { list(",").write(sorted($0)) ?? "0" }
    )

    private static func sorted(_ features: [String]) -> [String] {
        let order = ["network", "disk", "usb", "memory", "cpu", "cloudinit"]
        return order.filter(features.contains) + features.filter { !order.contains($0) }
    }
}
