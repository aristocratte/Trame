import Foundation
import Network

/// What became of putting up the firewall of the whole server.
public enum FirewallRaising: Hashable, Sendable {
    case isUp
    /// No new connection came through any more: it is down again.
    case shutUsOut
    /// The service that would take it down again is not running on this host: nothing was tried.
    case isUnwatched(Node.ID)
}

/// The two ends of the way to the server: the address this Mac comes from, and the one it goes to.
public struct WayIn: Hashable, Sendable {
    public let source: String
    public let destination: String

    public init(source: String, destination: String) { (self.source, self.destination) = (source, destination) }
}

extension ProxmoxClient {
    /// Puts the firewall of the whole server up, the way Proxmox means it to be done from afar: for a minute first, then for good once somebody has come in.
    ///
    /// - Parameters:
    ///   - nodes: every host.
    ///   - isRehearsed: whether to begin with that minute. The firewall made with nftables does not know about it.
    public func raiseFirewall(watchedBy nodes: [Node.ID], isRehearsed: Bool) async throws(ProxmoxError) -> FirewallRaising {
        try await raiseFirewall(watchedBy: nodes, isRehearsed: isRehearsed) { await letsUsIn() }
    }

    func raiseFirewall(watchedBy nodes: [Node.ID], isRehearsed: Bool, knocking letsUsIn: () async -> Bool) async throws(ProxmoxError) -> FirewallRaising {
        for node in nodes where isRehearsed {
            let state: String = try await api.call(.get, ["nodes", node, "services", "pve-firewall", "state"])["state"].decode()
            if state != "running" { return .isUnwatched(node) }
        }
        let options = ["cluster", "firewall", "options"]
        // Proxmox writes the time down in place of a number above 1, filters at once, and forgets it all a minute later.
        try await api.call(.put, options, ["enable": isRehearsed ? "2" : "1"])
        guard await letsUsIn() else {
            // The line that is open may still get through.
            do throws(ProxmoxError) { try await api.call(.put, options, ["delete": "enable"]) } catch {
                // The minute ends without us, when there is one.
                if !isRehearsed { throw error }
            }
            return .shutUsOut
        }
        if isRehearsed { try await api.call(.put, options, ["enable": "1"]) }
        return .isUp
    }

    /// Whether a new connection gets an answer. Those that are open say nothing: a firewall lets them go on.
    private func letsUsIn() async -> Bool {
        if (try? await api.address.probe()) != nil { return true }
        // Once more: a line can fail for other reasons, and the minute is not over.
        return (try? await api.address.probe()) != nil
    }

    /// `nil` when nobody answers. It takes a connection to know, closed at once.
    public func wayIn() async -> WayIn? {
        guard let port = NWEndpoint.Port(rawValue: UInt16(api.address.port)) else { return nil }
        let connection = NWConnection(host: .init(api.address.host), port: port, using: .tcp)
        let (states, continuation) = AsyncStream.makeStream(of: NWConnection.State.self)
        connection.stateUpdateHandler = { continuation.yield($0) }
        connection.start(queue: .global())
        let deadline = Task {
            try await Task.sleep(for: .seconds(5))
            continuation.finish()
        }
        defer {
            deadline.cancel()
            connection.cancel()
        }
        for await state in states {
            switch state {
            case .ready: return connection.currentPath.flatMap(WayIn.init(path:))
            case .waiting, .failed, .cancelled: return nil
            default: continue
            }
        }
        return nil
    }

    /// The address each host goes by, `192.168.1.125`. Whatever the rules say, Proxmox lets in the network it stands in.
    public func hostAddresses() async throws(ProxmoxError) -> [Node.ID: String] {
        var addresses: [Node.ID: String] = [:]
        for entry in try await api.call(.get, ["cluster", "status"]).elements() where try entry["type"].decode() == "node" {
            addresses[try entry["name"].decode()] = try entry["ip"].decodeIfPresent()
        }
        return addresses
    }
}

extension WayIn {
    fileprivate init?(path: NWPath) {
        guard let source = path.localEndpoint?.address, let destination = path.remoteEndpoint?.address else { return nil }
        self.init(source: source, destination: destination)
    }
}

extension NWEndpoint {
    /// Without the card it was seen on: `fe80::1%en0`.
    fileprivate var address: String? {
        guard case .hostPort(let host, _) = self else { return nil }
        return switch host {
        case .ipv4(let address): "\(address)".split(separator: "%").first.map(String.init)
        case .ipv6(let address): "\(address)".split(separator: "%").first.map(String.init)
        default: nil
        }
    }
}
