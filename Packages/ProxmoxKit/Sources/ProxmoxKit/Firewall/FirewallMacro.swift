import Foundation

public struct FirewallMacro: Hashable, Sendable, Identifiable {
    public let name: String
    public let summary: String

    public var id: String { name }

    public init(name: String, summary: String) {
        self.name = name
        self.summary = summary
    }
}

extension ProxmoxClient {
    /// The ready-made services Proxmox knows, by name: `SSH`, `HTTPS`…
    public func firewallMacros() async throws(ProxmoxError) -> [FirewallMacro] {
        try await api.call(.get, ["cluster", "firewall", "macros"]).elements()
            .map { macro throws(ProxmoxError) in FirewallMacro(name: try macro["macro"].decode(), summary: try macro["descr"].decodeIfPresent() ?? "") }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
