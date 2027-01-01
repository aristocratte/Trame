// What only containers have.

extension Setting where Value == Int64 {
    /// In bytes.
    public static var swap: Setting { Setting("swap", fallback: 512 << 20, spelled: .mebibytes) }
}

extension Setting where Value == Bool {
    /// Root inside is nobody on the host. Set for good when the container is created: a change is never sent.
    public static var isUnprivileged: Setting { Setting("unprivileged", fallback: false, spelled: .flag) }

    /// Containers inside the container, Docker for example.
    public static var allowsNesting: Setting { Setting("features", .field("nesting"), fallback: false, spelled: .flag) }
    /// Only means something for an unprivileged container.
    public static var allowsKeyctl: Setting { Setting("features", .field("keyctl"), fallback: false, spelled: .flag) }
    public static var allowsFUSE: Setting { Setting("features", .field("fuse"), fallback: false, spelled: .flag) }
    public static var allowsDeviceNodes: Setting { Setting("features", .field("mknod"), fallback: false, spelled: .flag) }

    public static var hasConsole: Setting { Setting("console", fallback: true, spelled: .flag) }
    public static var logsMore: Setting { Setting("debug", fallback: false, spelled: .flag) }
}

extension Setting where Value == [String] {
    /// Kinds of file systems it may mount itself: `nfs`, `cifs`. Privileged containers only.
    public static var mountableSystems: Setting { Setting("features", .field("mount"), fallback: [], spelled: .list(";")) }
    /// Variables given to its first process: `LANG=fr_FR.UTF-8`. Proxmox VE 9.1 and later.
    public static var environment: Setting { Setting("env", fallback: [], spelled: .variables) }
}

extension Setting where Value == Int {
    /// 0 to 6.
    public static var terminalCount: Setting { Setting("tty", fallback: 2, spelled: .count) }
}

extension Setting where Value == String {
    /// `tty`, `console` or `shell`.
    public static var consoleMode: Setting { Setting("cmode", fallback: "tty", spelled: .text) }
    public static var architecture: Setting { Setting("arch", fallback: "amd64", spelled: .text) }
    /// `host`, or `Europe/Paris`. Empty: whatever it has inside.
    public static var timezone: Setting { Setting("timezone", fallback: "", spelled: .text) }
    /// Proxmox VE 9.1 and later.
    public static var entryPoint: Setting { Setting("entrypoint", fallback: "/sbin/init", spelled: .text) }
}

extension Spelling where Value == [String] {
    /// Their values may hold anything but the character that separates them.
    fileprivate static let variables = Spelling(
        read: { $0.split(separator: "\0").map(String.init) },
        write: { $0.isEmpty ? nil : $0.joined(separator: "\0") }
    )
}
