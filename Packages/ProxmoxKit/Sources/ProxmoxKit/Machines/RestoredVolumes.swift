// Where the volumes of a container go when a backup is restored.

extension Configuration {
    /// From the text of a configuration file. The snapshots that can follow, each under its `[name]`, are left out.
    public init(file text: String) {
        let lines = text.split(separator: "\n").prefix { !$0.hasPrefix("[") }
        let options = lines.compactMap { $0.wholeMatch(of: /([a-z][a-z0-9_\-]*):\s*(\S.*)/) }.map { (String($0.1), String($0.2)) }
        self.init(Dictionary(options, uniquingKeysWith: { _, last in last }))
    }

    /// Asks for each volume where it was, as Proxmox does by itself for a virtual machine.
    ///
    /// For a container it only reads the sizes and the folders, and makes all the volumes on one storage: `local`, unless told.
    func placeVolumes(in parameters: inout Parameters) throws(ProxmoxError) {
        let volumes = (["rootfs"] + slots(of: "mp")).compactMap(disk)
        let storages = Set(volumes.compactMap(\.storage))
        guard storages.count > 1 else {
            parameters["storage"] = storages.first
            return
        }
        for volume in volumes {
            var fields = Fields(self[volume.id] ?? "")
            if let storage = volume.storage {
                guard let size = volume.size else { throw .unexpectedResponse("the backup does not say how large \(volume.id) is") }
                // `local-lvm:32.0` asks for a new volume of 32 GiB.
                fields.main = "\(storage):\(Double(size) / 1_073_741_824)"
                (fields["volume"], fields["size"]) = (nil, nil)
            }
            parameters[volume.id] = fields.text
        }
    }
}
