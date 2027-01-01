import ProxmoxKit

/// What a server says of a machine besides `ServerLink`: what is inside it, what runs it, and what another host would make of it.
nonisolated protocol MachineExtrasLink: Sendable {
    func guestReport(of machine: Machine) async throws(ProxmoxError) -> GuestReport?
    func monitor(_ command: String, of machine: Machine) async throws(ProxmoxError) -> String
    func outlook(of machine: Machine) async throws(ProxmoxError) -> MigrationOutlook?
}

nonisolated extension ProxmoxClient: MachineExtrasLink {}

extension ServerSession {
    /// Those a machine can be put in. Most servers have none.
    func pools() async -> [ResourcePool] { (try? await link.parts.accounts.resourcePools()) ?? [] }
}
