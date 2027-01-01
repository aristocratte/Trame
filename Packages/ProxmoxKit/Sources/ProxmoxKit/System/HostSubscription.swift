import Foundation

/// What Proxmox is paid for on a host: the sources of the enterprise, and help.
public struct HostSubscription: Hashable, Sendable {
    public let state: State
    /// `Proxmox VE Community Subscription 1 CPU/year`
    public let product: String?
    /// `pve1c-0123456789`
    public let key: String?
    public let ends: Date?
    /// What the shop said last, in its own words.
    public let message: String?

    public enum State: String, Hashable, Sendable {
        case active
        /// Never asked for, or taken away.
        case none = "notfound"
        /// The key is there, and has not been checked yet.
        case new
        case expired, suspended, invalid
    }

    public init(state: State, product: String? = nil, key: String? = nil, ends: Date? = nil, message: String? = nil) {
        (self.state, self.product, self.key, self.ends, self.message) = (state, product, key, ends, message)
    }

    /// `pve2c-0123456789`: the number of processors, the level, and the number itself.
    public static func isKey(_ text: String) -> Bool { text.wholeMatch(of: /pve[1248][cbsp]-[0-9a-f]{10}/) != nil }
}

extension ProxmoxClient {
    public func subscription(of node: Node.ID) async throws(ProxmoxError) -> HostSubscription {
        let answer = try await api.call(.get, ["nodes", node, "subscription"])
        let (state, ends): (String, String?) = (try answer["status"].decode(), try answer["nextduedate"].decodeIfPresent())
        return HostSubscription(
            state: HostSubscription.State(rawValue: state.lowercased()) ?? .invalid, product: try answer["productname"].decodeIfPresent(), key: try answer["key"].decodeIfPresent(),
            ends: ends.flatMap { try? Date($0, strategy: .iso8601.year().month().day()) }, message: try answer["message"].decodeIfPresent()
        )
    }

    /// The host shows it to the shop of Proxmox at once.
    public func set(subscriptionKey key: String, of node: Node.ID) async throws(ProxmoxError) {
        try await api.call(.put, ["nodes", node, "subscription"], ["key": key])
    }

    /// Asks the shop again, even if it was asked today.
    public func checkSubscription(of node: Node.ID) async throws(ProxmoxError) {
        try await api.call(.post, ["nodes", node, "subscription"], ["force": "1"])
    }

    public func removeSubscription(of node: Node.ID) async throws(ProxmoxError) {
        try await api.call(.delete, ["nodes", node, "subscription"])
    }
}
