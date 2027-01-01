import ProxmoxKit

/// The network of the copy, with what is written and not in use yet.
actor NetworkCopy: HostNetworkLink {
    private unowned let link: RecordedLink
    private var used: [HostInterface]
    private var written: [HostInterface]

    init(beside link: RecordedLink) {
        self.link = link
        var (home, lab) = (HostInterface(.bridge, named: "vmbr0", isActive: true), HostInterface(.bridge, named: "vmbr1", isActive: true))
        (home.address, home.gateway, home.ports) = ("192.168.1.125/24", "192.168.1.1", ["eno1"])
        lab.comment = "Labo réseau"
        used = [HostInterface(.card, named: "eno1", isActive: true), home, lab]
        written = used
    }

    func network(of node: Node.ID) -> HostNetwork { HostNetwork(interfaces: written, pending: written == used ? nil : difference) }

    private var difference: String {
        func lines(_ interfaces: [HostInterface]) -> [String] {
            interfaces.flatMap { ["auto \($0.name)", "iface \($0.name) inet \($0.address.isEmpty ? "manual" : "static")"] + ($0.address.isEmpty ? [] : ["\taddress \($0.address)"]) + ($0.ports.isEmpty ? [] : ["\tbridge-ports \($0.ports.joined(separator: " "))"]) }
        }
        let (old, new) = (lines(used), lines(written))
        return (["--- /etc/network/interfaces", "+++ /etc/network/interfaces.new"] + old.filter { !new.contains($0) }.map { "-\($0)" } + new.filter { !old.contains($0) }.map { "+\($0)" }).joined(separator: "\n")
    }

    func add(_ interface: HostInterface, on node: Node.ID) throws(ProxmoxError) {
        if written.contains(where: { $0.name == interface.name }) { throw .invalid("iface", "interface already exists") }
        try check(interface)
        written.append(interface)
    }

    func change(_ interface: HostInterface, to new: HostInterface, on node: Node.ID) throws(ProxmoxError) {
        try check(new)
        guard let index = written.firstIndex(where: { $0.name == interface.name }) else { throw .invalid("iface", "interface does not exist") }
        written[index] = new
    }

    /// The host has one way out for each version of IP.
    private func check(_ interface: HostInterface) throws(ProxmoxError) {
        if !interface.gateway.isEmpty, let other = written.first(where: { $0.name != interface.name && !$0.gateway.isEmpty }) {
            throw .invalid("gateway", "Default gateway already exists on interface '\(other.name)'.")
        }
    }

    func remove(_ interface: HostInterface, from node: Node.ID) { written.removeAll { $0.name == interface.name } }

    func applyNetwork(of node: Node.ID) async throws(ProxmoxError) -> TaskID {
        try await link.book.start("srvreload", about: "networking", lasting: 2, writing: []) { [weak self] () async throws(ProxmoxError) in await self?.use() }
    }

    private func use() { used = written }
    func revertNetwork(of node: Node.ID) { written = used }
}
