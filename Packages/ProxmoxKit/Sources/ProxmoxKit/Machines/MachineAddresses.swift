import Network

extension ProxmoxClient {
    /// What others can reach a running machine at, IPv4 first. Empty when nobody inside can answer.
    public func addresses(of machine: Machine) async throws(ProxmoxError) -> [String] {
        guard machine.load != nil else { return [] }
        let cards = try await setup(of: machine).current.networkCards(in: machine.kind)
        do {
            let interfaces = switch machine.kind {
            case .container: try await api.call(.get, machine.path + ["interfaces"])
            case .virtualMachine: try await askAgent(of: machine, to: "network-get-interfaces")
            }
            // Null for a container that has just stopped.
            if interfaces.isAbsent { return [] }
            return try cards.addresses(in: interfaces.elements())
        } catch .rejected, .forbidden {
            // No guest agent inside, or no right to question it.
            return []
        }
    }
}

extension [NetworkCard] {
    /// Bridges created inside the machine, by Docker for example, have hardware addresses Proxmox does not know. They are left out.
    fileprivate func addresses(in interfaces: [Payload]) throws(ProxmoxError) -> [String] {
        let known = Set(compactMap { $0.hardwareAddress?.lowercased() })
        var candidates: [String] = []
        for interface in interfaces {
            let name = interface["hardware-address"].isAbsent ? "hwaddr" : "hardware-address"
            guard let hardwareAddress: String = try interface[name].decodeIfPresent(), known.contains(hardwareAddress.lowercased())
            else { continue }
            candidates += try Self.addresses(on: interface)
        }
        return Self.reachable(candidates.compactMap(IPv4Address.init)) + Self.reachable(candidates.compactMap(IPv6Address.init))
    }

    private static func addresses(on interface: Payload) throws(ProxmoxError) -> [String] {
        let list = interface["ip-addresses"]
        guard list.isAbsent else {
            return try list.elements().map { entry throws(ProxmoxError) in try entry["ip-address"].decode() }
        }
        // Older hosts give one address of each family for a container: `"inet": "192.168.1.46/24"`.
        return ["inet", "inet6"].compactMap { family in
            String(loose: interface[family].value)?.split(separator: "/").first.map(String.init)
        }
    }

    private static func reachable(_ addresses: [some IPAddress]) -> [String] {
        addresses.filter { !$0.isLoopback && !$0.isLinkLocal }.map { "\($0)" }
    }
}
