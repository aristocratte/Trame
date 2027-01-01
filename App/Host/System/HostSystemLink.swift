import ProxmoxKit

/// The system of a host: its services, its journal, its names, its clock, its certificate, its subscription, its options.
nonisolated protocol HostSystemLink: CertificateLink {
    func services(of node: Node.ID) async throws(ProxmoxError) -> [HostService]
    func give(_ order: ServiceOrder, to service: HostService.ID, on node: Node.ID) async throws(ProxmoxError) -> TaskID
    func journal(of node: Node.ID, _ query: JournalQuery, after mark: JournalPage.Mark?) async throws(ProxmoxError) -> JournalPage

    func nameServers(of node: Node.ID) async throws(ProxmoxError) -> NameServers
    func set(_ servers: NameServers, of node: Node.ID) async throws(ProxmoxError)
    func hostsFile(of node: Node.ID) async throws(ProxmoxError) -> HostsFile
    func write(hostsFile text: String, of node: Node.ID, over known: HostsFile) async throws(ProxmoxError)
    func clock(of node: Node.ID) async throws(ProxmoxError) -> HostClock
    func set(zone: String, of node: Node.ID) async throws(ProxmoxError)

    func subscription(of node: Node.ID) async throws(ProxmoxError) -> HostSubscription
    func set(subscriptionKey key: String, of node: Node.ID) async throws(ProxmoxError)
    func checkSubscription(of node: Node.ID) async throws(ProxmoxError)
    func removeSubscription(of node: Node.ID) async throws(ProxmoxError)

    func startup(of node: Node.ID) async throws(ProxmoxError) -> HostStartup
    func set(_ startup: HostStartup, of node: Node.ID) async throws(ProxmoxError)
    func serverOptions() async throws(ProxmoxError) -> ServerOptions
    func change(_ options: ServerOptions, from known: ServerOptions) async throws(ProxmoxError)
}

nonisolated extension ProxmoxClient: HostSystemLink {}
