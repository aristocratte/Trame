// What virtual machines and containers have in common.

extension Setting where Value == String {
    /// A virtual machine has a `name`, a container a `hostname`. Letters, digits and dashes, with dots in between.
    public static func name(of kind: Machine.Kind) -> Setting {
        Setting(kind == .container ? "hostname" : "name", fallback: "", spelled: .text)
    }
    /// Markdown.
    public static var notes: Setting { Setting("description", fallback: "", spelled: .paragraphs) }
    /// `debian`, `l26`, `win11`… A container always has one.
    public static var system: Setting { Setting("ostype", fallback: "other", spelled: .text) }
    /// Addresses separated by spaces. Empty: the host's.
    public static var nameserver: Setting { Setting("nameserver", fallback: "", spelled: .text) }
    /// Empty: the host's.
    public static var searchDomain: Setting { Setting("searchdomain", fallback: "", spelled: .text) }
    /// A script of the host run at each step of the machine's life: `local:snippets/hook.sh`.
    public static var hookScript: Setting { Setting("hookscript", fallback: "", spelled: .text) }
}

extension Setting where Value == [String] {
    /// Proxmox may sort them and write them in lower case.
    public static var tags: Setting { Setting("tags", fallback: [], spelled: .list(";")) }
}

extension Setting where Value == Bool {
    public static var startsAtBoot: Setting { Setting("onboot", fallback: false, spelled: .flag) }
    /// Proxmox refuses to delete the machine or its disks.
    public static var isProtected: Setting { Setting("protection", fallback: false, spelled: .flag) }
}

extension Setting where Value == Int? {
    /// Per socket. `nil`: one for a virtual machine, all of them for a container.
    public static var cores: Setting { Setting("cores", fallback: nil, spelled: .maybe) }
    /// Share of the processor when everybody wants it, 1 to 10000. `nil`: 100, or 1024 on a host that still uses cgroup v1.
    public static var processorWeight: Setting { Setting("cpuunits", fallback: nil, spelled: .maybe) }
    /// Lowest first when the server starts, last when it stops.
    public static var startupOrder: Setting { Setting("startup", .main, fallback: nil, spelled: .maybe) }
    /// Seconds before the next machine starts.
    public static var startupDelay: Setting { Setting("startup", .field("up"), fallback: nil, spelled: .maybe) }
    /// Seconds given to shut down before the power is cut.
    public static var shutdownDelay: Setting { Setting("startup", .field("down"), fallback: nil, spelled: .maybe) }
}

extension Setting where Value == Double? {
    /// How many whole cores it may keep busy.
    public static var processorLimit: Setting { Setting("cpulimit", fallback: nil, spelled: .limit) }
}

extension Setting where Value == Int64 {
    /// In bytes, 16 MiB at least.
    public static var memory: Setting { Setting("memory", .main, fallback: 512 << 20, spelled: .mebibytes) }
}

extension Spelling where Value == String {
    /// Proxmox ends a container's notes with a new line, which nobody typed.
    fileprivate static let paragraphs = Spelling(
        read: { $0.hasSuffix("\n") ? String($0.dropLast()) : $0 },
        write: { $0.isEmpty ? nil : $0 + "\n" }
    )
}
