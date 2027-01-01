/// A program that runs in the background of a host.
public struct HostService: Hashable, Sendable, Identifiable {
    /// `pveproxy`
    public let id: String
    /// What systemd says of it, in English: `PVE API Proxy Server`.
    public let summary: String
    public let state: State
    /// `nil` for one that others start when they need it.
    public let startsWithHost: Bool?

    public enum State: Hashable, Sendable {
        case running
        /// It had one thing to do, and has done it.
        case finished
        case stopped
        case failed
        /// On its way to another state.
        case changing
    }

    public init(id: String, summary: String = "", state: State, startsWithHost: Bool? = true) {
        (self.id, self.summary, self.state, self.startsWithHost) = (id, summary, state, startsWithHost)
    }

    public var isRunning: Bool { state == .running || state == .finished }

    /// Without these there is no Proxmox left to ask anything of. It refuses to stop them.
    public var isEssential: Bool { ["pveproxy", "pvedaemon", "pve-cluster"].contains(id) }
}

public enum ServiceOrder: String, Hashable, Sendable {
    case start, stop, restart
    /// It starts anew without letting go of whoever it is talking to. One that cannot is restarted.
    case reload
}

extension ProxmoxClient {
    /// Those Proxmox looks after, as far as they are installed.
    public func services(of node: Node.ID) async throws(ProxmoxError) -> [HostService] {
        try await api.call(.get, ["nodes", node, "services"]).elements().map { entry throws(ProxmoxError) -> HostService? in
            let unit: String? = try entry["unit-state"].decodeIfPresent()
            guard unit != "not-found" else { return nil }
            return HostService(id: try entry["service"].decode(), summary: try entry["desc"].decodeIfPresent() ?? "", state: try HostService.State(entry: entry), startsWithHost: Self.startsWithHost(unit))
        }.compactMap(\.self)
    }

    public func give(_ order: ServiceOrder, to service: HostService.ID, on node: Node.ID) async throws(ProxmoxError) -> TaskID {
        try TaskID(parsing: await api.call(.post, ["nodes", node, "services", service, order.rawValue]).decode())
    }

    private static func startsWithHost(_ unit: String?) -> Bool? {
        switch unit {
        case "enabled", "enabled-runtime", "alias", "linked", "linked-runtime", "generated": true
        case "disabled", "masked", "masked-runtime": false
        default: nil
        }
    }
}

extension HostService.State {
    fileprivate init(entry: Payload) throws(ProxmoxError) {
        let detail: String = try entry["state"].decode()
        // Servers older than version 7.2 only have the detail.
        self = switch try entry["active-state"].decodeIfPresent() ?? detail as String {
        case "active", "running": detail == "exited" ? .finished : .running
        case "failed": .failed
        case "activating", "deactivating", "reloading", "refreshing": .changing
        default: detail == "failed" ? .failed : .stopped
        }
    }
}
