import ProxmoxKit

/// The network of a host: its cards, and the bridges its machines are plugged into.
nonisolated protocol HostNetworkLink: Sendable {
    func network(of node: Node.ID) async throws(ProxmoxError) -> HostNetwork
    // Written down, and not in use before it is applied.
    func add(_ interface: HostInterface, on node: Node.ID) async throws(ProxmoxError)
    func change(_ interface: HostInterface, to new: HostInterface, on node: Node.ID) async throws(ProxmoxError)
    func remove(_ interface: HostInterface, from node: Node.ID) async throws(ProxmoxError)
    func applyNetwork(of node: Node.ID) async throws(ProxmoxError) -> TaskID
    func revertNetwork(of node: Node.ID) async throws(ProxmoxError)
}

nonisolated extension ProxmoxClient: HostNetworkLink {}
