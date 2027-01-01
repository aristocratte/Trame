import Foundation

/// Something that came to a firewall, as its journal tells it.
public struct FirewallLogEntry: Hashable, Sendable, Identifiable {
    /// Its line in the journal, from 1.
    public let id: Int
    public let date: Date
    /// The list of rules that decided: `PVEFW-HOST-IN`, `tap110i0-IN`, `GROUP-web-IN`.
    public let chain: String
    /// `ACCEPT`, `DROP`, `REJECT`.
    public let action: String
    /// No rule was about it.
    public let isByPolicy: Bool
    public let source: String
    public let destination: String
    /// As in a rule: `tcp`.
    public let transport: String
    /// `nil` for what has no ports, like a ping.
    public let destinationPort: Int?

    public init(
        id: Int, date: Date, chain: String, action: String, isByPolicy: Bool, source: String, destination: String, transport: String, destinationPort: Int?
    ) {
        (self.id, self.date, self.chain, self.action, self.isByPolicy) = (id, date, chain, action, isByPolicy)
        (self.source, self.destination, self.transport, self.destinationPort) = (source, destination, transport, destinationPort)
    }
}

public struct FirewallLog: Hashable, Sendable {
    /// The oldest first.
    public let entries: [FirewallLogEntry]
    /// Where the journal ended when it was read.
    public let end: Int

    public init(entries: [FirewallLogEntry], end: Int) { (self.entries, self.end) = (entries, end) }
}

extension ProxmoxClient {
    /// Only a host and a machine keep a journal.
    ///
    /// - Parameter line: what comes after it. `nil`: the last lines.
    public func firewallLog(of place: FirewallPlace, after line: Int?) async throws(ProxmoxError) -> FirewallLog {
        guard let path = place.path(of: .log) else { return FirewallLog(entries: [], end: 0) }
        func read(from start: Int, limit: Int) async throws(ProxmoxError) -> (lines: Payload, end: Int) {
            let envelope = try await api.envelope(.get, path, ["start": String(start), "limit": String(limit)])
            return (envelope["data"], try envelope["total"].decodeIfPresent() ?? 0)
        }

        let start: Int = if let line { line } else { max(0, try await read(from: 0, limit: 1).end - 300) }
        let answer = try await read(from: start, limit: 1000)
        // The journal starts again from nothing every night.
        if answer.end < start { return try await firewallLog(of: place, after: 0) }
        let lines = try answer.lines.elements()
        // Proxmox makes this line up when there is none.
        if try lines.first?["t"].decodeIfPresent() == "no content" { return FirewallLog(entries: [], end: 0) }
        var entries: [FirewallLogEntry] = []
        for line in lines { if let entry = try FirewallLogEntry(line: line) { entries.append(entry) } }
        return FirewallLog(entries: entries, end: try lines.last?["n"].decode() ?? start)
    }
}

extension FirewallLogEntry {
    /// `109 6 veth109i0-IN 31/Dec/2026:14:39:51 +0100 policy DROP: IN=fwbr109i0 … SRC=192.168.1.20 DST=192.168.1.74 … PROTO=TCP SPT=51234 DPT=22 …`
    ///
    /// `nil` for what the service says about itself.
    init?(line: Payload) throws(ProxmoxError) {
        let text: String = try line["t"].decodeIfPresent() ?? ""
        guard let parts = text.wholeMatch(of: /\d+ \d+ (\S+) (\S+ [+\-]\d{4}) (policy )?(ACCEPT|DROP|REJECT): (.*)/), let date = Self.date(parts.2) else { return nil }
        var fields: [Substring: Substring] = [:]
        for field in parts.5.split(separator: " ") {
            let halves = field.split(separator: "=", maxSplits: 1)
            // What a refusal quotes comes last, between brackets, under the same names.
            if halves.count == 2, fields[halves[0]] == nil { fields[halves[0]] = halves[1] }
        }
        guard let source = fields["SRC"], let destination = fields["DST"], let transport = fields["PROTO"] else { return nil }
        self.init(
            id: try line["n"].decode(), date: date, chain: String(parts.1), action: String(parts.4), isByPolicy: parts.3 != nil, source: String(source),
            destination: String(destination), transport: transport.lowercased(), destinationPort: fields["DPT"].flatMap { Int($0) }
        )
    }

    /// `31/Dec/2026:14:39:51 +0100`
    private static func date(_ text: Substring) -> Date? {
        guard let parts = text.wholeMatch(of: /(\d+)\/(\w{3})\/(\d{4}):(\d\d):(\d\d):(\d\d) ([+\-])(\d\d)(\d\d)/) else { return nil }
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        guard let month = months.firstIndex(of: String(parts.2)), let hours = Int(parts.8), let minutes = Int(parts.9) else { return nil }
        let offset = (hours * 3600 + minutes * 60) * (parts.7 == "-" ? -1 : 1)
        return DateComponents(
            calendar: Calendar(identifier: .gregorian), timeZone: TimeZone(secondsFromGMT: offset), year: Int(parts.3), month: month + 1, day: Int(parts.1),
            hour: Int(parts.4), minute: Int(parts.5), second: Int(parts.6)
        ).date
    }
}
