import Foundation

/// The time as a host has it.
public struct HostClock: Hashable, Sendable {
    /// `Europe/Paris`
    public let zone: String
    /// How far it is ahead of this Mac, in seconds. Behind when negative. Good to a second or so.
    public let lead: TimeInterval

    public init(zone: String, lead: TimeInterval) { (self.zone, self.lead) = (zone, lead) }

    /// Codes of six digits are refused past half a minute, and certificates seem to be from another day.
    public var isOff: Bool { abs(lead) > 15 }
}

extension ProxmoxClient {
    public func clock(of node: Node.ID) async throws(ProxmoxError) -> HostClock {
        let asked = Date.now
        let answer = try await api.call(.get, ["nodes", node, "time"])
        // It was read halfway between the question and the answer, and has lost its fraction of a second.
        let middle = asked.addingTimeInterval(Date.now.timeIntervalSince(asked) / 2)
        return HostClock(zone: try answer["timezone"].decode(), lead: (try answer["time"].decode() as Date).timeIntervalSince(middle) + 0.5)
    }

    public func set(zone: String, of node: Node.ID) async throws(ProxmoxError) {
        try await api.call(.put, ["nodes", node, "time"], ["timezone": zone])
    }
}
