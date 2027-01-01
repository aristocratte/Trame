import Network

/// Who a host asks when it looks for a name.
public struct NameServers: Hashable, Sendable {
    /// Three at most, in the order they are asked.
    public var addresses: [String]
    /// Added to a name without a dot: `lan`.
    public var domain: String

    public init(addresses: [String], domain: String) { (self.addresses, self.domain) = (addresses, domain) }

    /// Proxmox wants the four numbers of an IPv4 address, or an IPv6 one.
    public static func isAddress(_ text: String) -> Bool {
        text.contains(":") ? IPv6Address(text) != nil : text.wholeMatch(of: /[0-9]{1,3}(\.[0-9]{1,3}){3}/) != nil && IPv4Address(text) != nil
    }

    /// Tailscale answers itself at that address, and writes the file again whenever it feels like it.
    public var belongToTailscale: Bool { addresses.contains("100.100.100.100") }
}

/// The file `/etc/hosts`. Goes back with a change, so that Proxmox refuses it if it has been written elsewhere since.
public struct HostsFile: Hashable, Sendable {
    public let text: String
    let digest: String?

    public init(text: String, digest: String? = nil) { (self.text, self.digest) = (text, digest) }

    /// The lines Proxmox would not take, with their number from 1.
    public static func faults(in text: String) -> [Fault] {
        entries(in: text).flatMap { entry -> [Fault] in
            let address = NameServers.isAddress(entry.address) ? [] : [Fault(line: entry.line, reason: .notAnAddress(entry.address))]
            let names = entry.names.filter { $0.wholeMatch(of: /[.\-a-zA-Z0-9]+/) == nil }.map { Fault(line: entry.line, reason: .notAName($0)) }
            return address + names + (entry.names.isEmpty ? [Fault(line: entry.line, reason: .nameless)] : [])
        }
    }

    /// The address it gives to a name, `nil` when it does not say.
    public static func address(of name: String, in text: String) -> String? { entries(in: text).first { $0.names.contains(name) }?.address }

    public struct Fault: Hashable, Sendable {
        public let line: Int
        public let reason: Reason

        public enum Reason: Hashable, Sendable {
            case notAnAddress(String)
            case notAName(String)
            case nameless
        }
    }

    private static func entries(in text: String) -> [(line: Int, address: String, names: [String])] {
        text.split(separator: "\n", omittingEmptySubsequences: false).enumerated().compactMap { index, line in
            let words = line.split(whereSeparator: \.isWhitespace).map(String.init)
            guard let address = words.first, !address.hasPrefix("#") else { return nil }
            return (index + 1, address, Array(words.dropFirst()))
        }
    }
}

extension ProxmoxClient {
    public func nameServers(of node: Node.ID) async throws(ProxmoxError) -> NameServers {
        let answer = try await api.call(.get, ["nodes", node, "dns"])
        let addresses = try ["dns1", "dns2", "dns3"].map { name throws(ProxmoxError) -> String? in try answer[name].decodeIfPresent() }.compactMap(\.self)
        return NameServers(addresses: addresses, domain: try answer["search"].decodeIfPresent() ?? "")
    }

    public func set(_ servers: NameServers, of node: Node.ID) async throws(ProxmoxError) {
        var parameters: Parameters = ["search": servers.domain]
        for (index, address) in servers.addresses.prefix(3).enumerated() { parameters["dns\(index + 1)"] = address }
        try await api.call(.put, ["nodes", node, "dns"], parameters)
    }

    public func hostsFile(of node: Node.ID) async throws(ProxmoxError) -> HostsFile {
        let answer = try await api.call(.get, ["nodes", node, "hosts"])
        return HostsFile(text: try answer["data"].decodeIfPresent() ?? "", digest: try answer["digest"].decodeIfPresent())
    }

    /// - Parameter known: as it was read before it was changed.
    public func write(hostsFile text: String, of node: Node.ID, over known: HostsFile) async throws(ProxmoxError) {
        var parameters: Parameters = ["data": text.hasSuffix("\n") ? text : text + "\n"]
        parameters["digest"] = known.digest
        try await api.call(.post, ["nodes", node, "hosts"], parameters)
    }
}
