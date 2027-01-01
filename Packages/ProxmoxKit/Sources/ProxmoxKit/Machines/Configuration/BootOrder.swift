extension Setting where Value == [String] {
    /// The disks and cards it tries, in order: `scsi0`, `net0`. Empty: it tries none.
    public static var bootDevices: Setting {
        Setting(
            id: "boot.order", option: "boot", fallback: [],
            read: { $0.bootOrder },
            write: { devices, configuration in
                configuration["boot"] = configuration.found["boot"]
                // Not removed when it is empty: Proxmox would then try what it usually does.
                if configuration.bootOrder != devices { configuration["boot"] = devices.isEmpty ? "" : "order=\(devices.joined(separator: ";"))" }
            }
        )
    }
}

extension Configuration {
    /// Before version 6.3 there was a letter for each kind of device, and it still goes by `cdn` when nothing is written.
    fileprivate var bootOrder: [String] {
        let fields = Fields(self["boot"] ?? "cdn")
        guard let letters = fields["legacy"] ?? fields.main else { return Spelling.list(";").read(fields["order"] ?? "") ?? [] }
        return letters.flatMap { letter -> [String] in
            switch letter {
            case "c": self["bootdisk"].flatMap(disk).map { [$0.id] } ?? []
            case "d": disks.filter { $0.use == .media && !$0.isCloudInit }.map(\.id)
            case "n": slots(of: "net")
            default: []
            }
        }
    }
}
