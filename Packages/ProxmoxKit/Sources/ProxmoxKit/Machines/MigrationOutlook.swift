/// What stands in the way of a virtual machine that would go to another node.
public struct MigrationOutlook: Hashable, Sendable {
    /// What each node lacks, storages and devices, for those that lack something.
    public var missing: [Node.ID: [String]] = [:]
    /// Devices of this node plugged into the machine, which stay here: `hostpci0`, `usb0`.
    public var devices: [String] = []
    /// The disc in its drive, when it is on a storage of this node alone: `local:iso/debian.iso`.
    public var disc: Volume.ID?

    public init() {}
}

extension ProxmoxClient {
    /// - Returns: `nil` for a container, of which Proxmox says nothing before version 9.
    public func outlook(of machine: Machine) async throws(ProxmoxError) -> MigrationOutlook? {
        guard machine.kind == .virtualMachine else { return nil }
        let answer = try await api.call(.get, machine.path + ["migrate"])
        var outlook = MigrationOutlook()
        for (node, lacks) in answer["not_allowed_nodes"].fields {
            var missing: [String] = []
            for reason in ["unavailable_storages", "unavailable-resources"] where !lacks[reason].isAbsent {
                missing += try lacks[reason].elements().map { name throws(ProxmoxError) in try name.decode() }
            }
            if !missing.isEmpty { outlook.missing[node] = missing }
        }
        // Those that are mapped are known to the other nodes too.
        let mapped = Set(answer["mapped-resource-info"].fields.map(\.key))
        outlook.devices = try answer["local_resources"].elements().map { name throws(ProxmoxError) in try name.decode() }.filter { !mapped.contains($0) }
        for disk in try answer["local_disks"].elements() where try disk["cdrom"].decodeIfPresent() ?? false {
            // The drive of cloud-init is made again over there.
            let volume: Volume.ID = try disk["volid"].decode()
            if !Disk(id: "", volume: volume, size: nil, use: .media).isCloudInit { outlook.disc = volume }
        }
        return outlook
    }
}
