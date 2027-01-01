/// What an option made of several values is about, and what Proxmox demands of it. The order of the values says nothing.
struct OptionLayout: Sendable {
    /// The names of its main value, the usual one first: `cputype` in `cpu`.
    var main: [String] = []
    var need = Need.none
    /// Written without its name, `host` rather than `cputype=host`. Both are read.
    var isBare = true

    enum Need: Sendable {
        /// The option does without its main value.
        case none
        /// Proxmox refuses the others without it, and it says nothing when it is alone: `agent: 0`.
        case usual(String)
        /// Nothing is left without it: a disk without a volume. Some options may leave it out, and mean this.
        case essential(meaning: String? = nil)
        /// Proxmox refuses to forget the option, so even the usual value is written down.
        case permanent
    }

    /// By family: `scsi` for `scsi0`.
    private static let known: [String: OptionLayout] = [
        "agent": OptionLayout(main: ["enabled"], need: .usual("0")),
        "cpu": OptionLayout(main: ["cputype"], need: .usual("kvm64")),
        "machine": OptionLayout(main: ["type"]),
        "memory": OptionLayout(main: ["current"], need: .permanent),
        "startup": OptionLayout(main: ["order"]),
        "vga": OptionLayout(main: ["type"]),
        "amd-sev": OptionLayout(main: ["type"], need: .essential()),
        "intel-tdx": OptionLayout(main: ["type"], need: .essential()),
        "cicustom": OptionLayout(), "features": OptionLayout(), "smbios": OptionLayout(), "spice_enhancements": OptionLayout(),

        // The model of a card is written in its own way: see `NetworkCard`.
        "net": OptionLayout(), "ipconfig": OptionLayout(),
        "usb": OptionLayout(main: ["host"]),
        "hostpci": OptionLayout(main: ["host"]),
        "dev": OptionLayout(main: ["path"]),
        "virtiofs": OptionLayout(main: ["dirid"], need: .essential()),
        "rng": OptionLayout(main: ["source"], need: .essential()),
        "watchdog": OptionLayout(main: ["model"], need: .essential(meaning: "i6300esb")),
        "audio": OptionLayout(main: ["device"], need: .essential(), isBare: false),

        "virtio": drive, "scsi": drive, "sata": drive, "ide": drive, "efidisk": drive, "tpmstate": drive,
        "rootfs": OptionLayout(main: ["volume"], need: .essential()),
        "mp": OptionLayout(main: ["volume"], need: .essential()),
        "unused": OptionLayout(main: ["file", "volume"], need: .essential()),
    ]
    private static let drive = OptionLayout(main: ["file", "volume"], need: .essential())

    /// `nil` for an option that is one text.
    static func of(_ option: String) -> OptionLayout? { known[option.family] }

    func main(of fields: Fields) -> String? {
        if case .essential(let meaning) = need, !fields.isEmpty { return written(in: fields) ?? meaning }
        return written(in: fields)
    }

    /// - Parameter found: the option as it was found, whose spelling is kept.
    func write(_ value: String?, asMainOf fields: inout Fields, found: Fields) {
        var value = value
        switch need {
        case .essential where value == nil:
            fields = Fields("")
            return
        case .usual(let usual): value = value ?? usual
        case .essential, .none, .permanent: break
        }
        if let name = main.first(where: { fields[$0] != nil }) ?? main.first(where: { found[$0] != nil }) ?? (isBare ? nil : main.first) {
            fields[name] = value
        } else {
            fields.main = value
        }
    }

    /// Adds the main value Proxmox demands with the others, and takes it away when it says nothing alone.
    func settle(_ fields: inout Fields) {
        guard !fields.isEmpty else { return }
        let value = written(in: fields)
        switch need {
        case .usual(let usual):
            if value == nil { fields.main = usual } else if value == usual, fields.names.allSatisfy(main.contains) { fields = Fields("") }
        case .essential(let meaning?):
            if value == nil { fields.main = meaning }
        case .essential, .none, .permanent: break
        }
    }

    private func written(in fields: Fields) -> String? {
        main.lazy.compactMap { fields[$0] }.first ?? fields.main
    }
}

extension String {
    /// `net0` is one of the `net`.
    var family: String { String(prefix { !$0.isNumber }) }
}
