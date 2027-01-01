import Foundation

/// What a host has to offer when a machine is set up.
public struct HostOffer: Hashable, Sendable {
    public let bridges: [Bridge]
    /// `host`, `x86-64-v2-AES`, `kvm64`…
    public let processorModels: [String]
    /// `pc-q35-9.0`, `pc-i440fx-9.0`…, newest first.
    public let chipsets: [String]
    public let pciDevices: [HostDevice]
    public let usbDevices: [HostDevice]
    /// Folders shared by name with virtual machines.
    public let sharedFolders: [String]

    public struct Bridge: Hashable, Sendable, Identifiable {
        /// `vmbr0`
        public let name: String
        /// `192.168.1.125/24`
        public let address: String?
        public let comment: String?

        public var id: String { name }

        public init(name: String, address: String?, comment: String?) {
            self.name = name
            self.address = address
            self.comment = comment
        }
    }

    public struct HostDevice: Hashable, Sendable, Identifiable {
        /// What goes in the configuration: `0000:01:00.0`, `046d:c52b`.
        public let id: String
        /// `Intel Corporation UHD Graphics 630`
        public let name: String

        public init(id: String, name: String) {
            self.id = id
            self.name = name
        }
    }

    public init(bridges: [Bridge], processorModels: [String], chipsets: [String], pciDevices: [HostDevice], usbDevices: [HostDevice], sharedFolders: [String]) {
        self.bridges = bridges
        self.processorModels = processorModels
        self.chipsets = chipsets
        self.pciDevices = pciDevices
        self.usbDevices = usbDevices
        self.sharedFolders = sharedFolders
    }
}

extension ProxmoxClient {
    /// What the account may not see is left empty rather than refused.
    public func offer(of node: Node.ID) async throws(ProxmoxError) -> HostOffer {
        let host = ["nodes", node]
        return HostOffer(
            // Every version lists its bridges, to every account: a refusal here comes from a host that does not answer.
            bridges: try await api.call(.get, host + ["network"], ["type": "any_bridge"]).elements()
                .map(HostOffer.Bridge.init(entry:)).sorted(using: KeyPathComparator(\.name, comparator: .localizedStandard)),
            processorModels: try await list(host + ["capabilities", "qemu", "cpu"]).texts("name"),
            chipsets: try await list(host + ["capabilities", "qemu", "machines"]).map(Chipset.init(entry:)).sorted(using: Chipset.newestFirst).map(\.id),
            pciDevices: try await list(host + ["hardware", "pci"]).map(HostOffer.HostDevice.init(pci:)),
            usbDevices: try await list(host + ["hardware", "usb"]).map(HostOffer.HostDevice.init(usb:)).compactMap(\.self).withoutTwins,
            // Version 8.4 and later.
            sharedFolders: try await list(["cluster", "mapping", "dir"]).filter { $0.isMapped(on: node) }.texts("id")
        )
    }

    /// Empty when this account may not see it, or when this version does not have it.
    private func list(_ path: [String]) async throws(ProxmoxError) -> [Payload] {
        do {
            return try await api.call(.get, path).elements()
        } catch .forbidden, .rejected {
            return []
        }
    }
}

private struct Chipset {
    /// `pc-q35-9.2+pve1`
    let id: String
    /// `9.2+pve1`
    let version: String

    init(entry: Payload) throws(ProxmoxError) {
        id = try entry["id"].decode()
        version = try entry["version"].decode()
    }

    /// For the same version, q35 comes first.
    static var newestFirst: [KeyPathComparator<Chipset>] {
        [KeyPathComparator(\.version, comparator: .localizedStandard, order: .reverse), KeyPathComparator(\.id, order: .reverse)]
    }
}

extension HostOffer.Bridge {
    fileprivate init(entry: Payload) throws(ProxmoxError) {
        let (address, address6): (String?, String?) = (try entry["cidr"].decodeIfPresent(), try entry["cidr6"].decodeIfPresent())
        let comment: String? = try entry["comments"].decodeIfPresent()
        self.init(name: try entry["iface"].decode(), address: address ?? address6, comment: comment?.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}

extension HostOffer.HostDevice {
    fileprivate init(pci: Payload) throws(ProxmoxError) {
        let id: String = try pci["id"].decode()
        self.init(id: id, name: try Self.name([pci["vendor_name"], pci["device_name"]]) ?? id)
    }

    /// `nil` for a hub: what is plugged into it is listed apart.
    fileprivate init?(usb: Payload) throws(ProxmoxError) {
        if Int(loose: usb["class"].value) == 9 { return nil }
        let id = "\(try usb["vendid"].decode() as String):\(try usb["prodid"].decode() as String)"
        self.init(id: id, name: try Self.name([usb["manufacturer"], usb["product"]]) ?? id)
    }

    /// Either half can be missing, or both.
    private static func name(_ parts: [Payload]) throws(ProxmoxError) -> String? {
        let known = try parts.map { part throws(ProxmoxError) -> String? in try part.decodeIfPresent() }.compactMap(\.self)
        return known.isEmpty ? nil : known.joined(separator: " ")
    }
}

extension [HostOffer.HostDevice] {
    /// Two keys of the same model have the same identifier: the machine gets whichever is there.
    fileprivate var withoutTwins: [HostOffer.HostDevice] {
        var seen: Set<String> = []
        return filter { seen.insert($0.id).inserted }
    }
}

extension [Payload] {
    /// One text of each entry, sorted.
    fileprivate func texts(_ key: String) throws(ProxmoxError) -> [String] {
        try map { entry throws(ProxmoxError) in try entry[key].decode() as String }.sorted(using: .localizedStandard)
    }
}

extension Payload {
    /// A shared folder has a path on each node it exists on: `node=pve,path=/mnt/photos`.
    fileprivate func isMapped(on node: Node.ID) -> Bool {
        ((try? self["map"].elements()) ?? []).contains { Fields(String(loose: $0.value) ?? "")["node"] == node }
    }
}
