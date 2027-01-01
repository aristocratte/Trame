// What can be set on the devices handed to a machine, whose slot is given: `usb0`, `hostpci0`, `dev0`.

extension Setting where Value == String {
    /// `046d:c52b`, `1-1.2`, or `spice`.
    public static func usbDevice(of slot: String) -> Setting { Setting(slot, .main, fallback: "", spelled: .text) }
    /// `0000:01:00.0`, or `0000:01:00` for all its functions.
    public static func pciDevice(of slot: String) -> Setting { Setting(slot, .main, fallback: "", spelled: .text) }
    /// A name given to the device for the whole cluster, instead of the device itself.
    public static func deviceMapping(of slot: String) -> Setting { Setting(slot, .field("mapping"), fallback: "", spelled: .text) }
    /// The slice of a graphics card: `nvidia-63`.
    public static func mediatedDevice(of slot: String) -> Setting { Setting(slot, .field("mdev"), fallback: "", spelled: .text) }
    /// A file of the host that replaces the firmware of the card, in `/usr/share/kvm`: `vbios.bin`.
    public static func firmwareFile(of slot: String) -> Setting { Setting(slot, .field("romfile"), fallback: "", spelled: .text) }
    /// Who the card claims to be made by, instead of the truth: `0x10de`. Empty: the truth.
    public static func claimedVendor(of slot: String) -> Setting { Setting(slot, .field("vendor-id"), fallback: "", spelled: .text) }
    /// What the card claims to be: `0x1c82`.
    public static func claimedDevice(of slot: String) -> Setting { Setting(slot, .field("device-id"), fallback: "", spelled: .text) }
    /// The brand that sells it.
    public static func claimedSubVendor(of slot: String) -> Setting { Setting(slot, .field("sub-vendor-id"), fallback: "", spelled: .text) }
    /// Its model for that brand.
    public static func claimedSubDevice(of slot: String) -> Setting { Setting(slot, .field("sub-device-id"), fallback: "", spelled: .text) }

    /// `socket`, or `/dev/ttyS0` of the host.
    public static func serialPort(of slot: String) -> Setting { Setting(slot, fallback: "", spelled: .text) }

    /// `ich9-intel-hda`, `intel-hda`, `AC97`. Empty: no sound card.
    public static var soundCard: Setting { Setting("audio0", .main, fallback: "", spelled: .text) }
    /// `spice` or `none`.
    public static var soundOutput: Setting { Setting("audio0", .field("driver"), fallback: "spice", spelled: .text) }

    /// `/dev/urandom`, `/dev/random`, `/dev/hwrng`. Empty: no generator.
    public static var randomSource: Setting { Setting("rng0", .main, fallback: "", spelled: .text) }

    /// `i6300esb`, or `ib700` until Proxmox VE 9.2. Empty: no watchdog.
    public static var watchdogModel: Setting { Setting("watchdog", .main, fallback: "", spelled: .text) }
    /// `reset`, `shutdown`, `poweroff`, `pause`, `debug`, `none`. Empty: `reset`.
    public static var watchdogAction: Setting { Setting("watchdog", .field("action"), fallback: "", spelled: .text) }

    /// A folder of the host shared with a virtual machine, by its cluster-wide name. Empty: none.
    public static func sharedFolder(of slot: String) -> Setting { Setting(slot, .main, fallback: "", spelled: .text) }
    /// `auto`, `always`, `metadata`, `never`.
    public static func sharedFolderCache(of slot: String) -> Setting { Setting(slot, .field("cache"), fallback: "auto", spelled: .text) }

    /// `/dev/dri/renderD128`: a device of the host handed to a container.
    public static func devicePath(of slot: String) -> Setting { Setting(slot, .main, fallback: "", spelled: .text) }
    /// `0660`
    public static func deviceMode(of slot: String) -> Setting { Setting(slot, .field("mode"), fallback: "", spelled: .text) }

    /// `4m` or `2m`.
    public static var firmwareDiskSize: Setting { Setting("efidisk0", .field("efitype"), fallback: "2m", spelled: .text) }
    /// `v2.0` or `v1.2`. Set for good when the module is added.
    public static var trustedModuleVersion: Setting { Setting("tpmstate0", .field("version"), fallback: "v1.2", spelled: .text) }
}

extension Setting where Value == Bool {
    public static func isUSB3(_ slot: String) -> Setting { Setting(slot, .field("usb3"), fallback: false, spelled: .flag) }

    /// Needs the q35 chipset.
    public static func isPCIExpress(_ slot: String) -> Setting { Setting(slot, .field("pcie"), fallback: false, spelled: .flag) }
    public static func exposesFirmware(_ slot: String) -> Setting { Setting(slot, .field("rombar"), fallback: true, spelled: .flag) }
    /// The screen of the machine comes out of this card.
    public static func isMainGraphics(_ slot: String) -> Setting { Setting(slot, .field("x-vga"), fallback: false, spelled: .flag) }

    public static func bypassesCache(_ slot: String) -> Setting { Setting(slot, .field("direct-io"), fallback: false, spelled: .flag) }
    public static func exposesAccessLists(_ slot: String) -> Setting { Setting(slot, .field("expose-acl"), fallback: false, spelled: .flag) }
    public static func exposesAttributes(_ slot: String) -> Setting { Setting(slot, .field("expose-xattr"), fallback: false, spelled: .flag) }

    public static func deniesWriting(_ slot: String) -> Setting { Setting(slot, .field("deny-write"), fallback: false, spelled: .flag) }

    /// Secure Boot starts with the keys of Microsoft and of the distributions. Needs `4m`.
    public static var hasSecureBootKeys: Setting { Setting("efidisk0", .field("pre-enrolled-keys"), fallback: false, spelled: .flag) }
}

extension Setting where Value == Int? {
    public static func deviceUser(of slot: String) -> Setting { Setting(slot, .field("uid"), fallback: nil, spelled: .maybe) }
    public static func deviceGroup(of slot: String) -> Setting { Setting(slot, .field("gid"), fallback: nil, spelled: .maybe) }
    /// Bytes it may take each period. `nil`: 1024. `0`: as many as it wants.
    public static var randomBytes: Setting { Setting("rng0", .field("max_bytes"), fallback: nil, spelled: .maybe) }
    /// Milliseconds. `nil`: 1000.
    public static var randomPeriod: Setting { Setting("rng0", .field("period"), fallback: nil, spelled: .maybe) }
}
