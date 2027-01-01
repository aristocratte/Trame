import ProxmoxKit

/// The disks that are really in a host, and what is made of them.
nonisolated protocol HostDisksLink: Sendable {
    func physicalDisks(of node: Node.ID) async throws(ProxmoxError) -> [HostDisk]
    func report(on disk: HostDisk.ID, of node: Node.ID) async throws(ProxmoxError) -> DiskReport
    func diskPools(of node: Node.ID) async throws(ProxmoxError) -> [DiskPool]
    // Each of these loses all that is on the disks.
    func make(_ plan: DiskPlan, on node: Node.ID) async throws(ProxmoxError) -> TaskID
    func destroy(_ pool: DiskPool, on node: Node.ID) async throws(ProxmoxError) -> TaskID
    func wipe(_ path: String, on node: Node.ID) async throws(ProxmoxError) -> TaskID
    func prepare(_ disk: HostDisk.ID, on node: Node.ID) async throws(ProxmoxError) -> TaskID
}

nonisolated extension ProxmoxClient: HostDisksLink {}
