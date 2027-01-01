import ProxmoxKit

/// How a host does as a whole, and turning it off.
nonisolated protocol HostOverviewLink: Sendable {
    func history(of node: Node.ID, over span: HistorySpan) async throws(ProxmoxError) -> [UsageSample]
    /// Those that no scheduled backup takes.
    func machinesWithoutBackupJob() async throws(ProxmoxError) -> Set<Machine.ID>

    func notes(of node: Node.ID) async throws(ProxmoxError) -> HostNotes
    func write(notes: String, of node: Node.ID, over known: HostNotes) async throws(ProxmoxError)

    func start(_ machines: [Machine.ID], on node: Node.ID) async throws(ProxmoxError) -> TaskID
    func shutDown(_ machines: [Machine.ID], on node: Node.ID, cuttingPower: Bool) async throws(ProxmoxError) -> TaskID
    func restart(_ node: Node.ID) async throws(ProxmoxError)
    func shutDown(_ node: Node.ID) async throws(ProxmoxError)
    func wake(_ node: Node.ID) async throws(ProxmoxError)
}

nonisolated extension ProxmoxClient: HostOverviewLink {}
