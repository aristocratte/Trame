import Foundation

/// What is wanted of the journal of a host.
public struct JournalQuery: Hashable, Sendable {
    /// One of those `services(of:)` gives. `nil` for all that is written.
    public var service: HostService.ID?
    public var since: Date?
    public var until: Date?
    /// Of the host. It is asked for hours as it reads them on its own clock.
    public var zone: TimeZone

    public init(service: HostService.ID? = nil, since: Date? = nil, until: Date? = nil, zone: TimeZone = .current) {
        (self.service, self.since, self.until, self.zone) = (service, since, until, zone)
    }
}

/// A part of the journal, oldest line first, and where it goes on.
public struct JournalPage: Hashable, Sendable {
    public let lines: [JournalLine]
    public let end: Mark

    public enum Mark: Hashable, Sendable {
        /// The place of the last line, as systemd knows it.
        case cursor(String)
        /// That many lines of what was asked for have been read.
        case count(Int)
        /// Nothing has been read: the next page starts where this one did.
        case start
    }

    public init(lines: [JournalLine], end: Mark) { (self.lines, self.end) = (lines, end) }
}

public struct JournalLine: Hashable, Sendable {
    /// `Dec 27`
    public let day: String
    /// `16:41:02`, on the clock of the host.
    public let time: String
    /// `pvedaemon`
    public let program: String
    /// May have several lines.
    public let message: String

    public init(day: String, time: String, program: String, message: String) { (self.day, self.time, self.program, self.message) = (day, time, program, message) }

    /// Between the last line before the host went off and the first one after it came back.
    public var isRestart: Bool { program.isEmpty && (message.hasPrefix("-- Reboot") || message.hasPrefix("-- Boot ")) }

    /// `Dec 27 16:41:02 aris pvedaemon[1234]: <root@pam> successful auth`. What does not look like that is a message and nothing else.
    init(_ text: String) {
        if let parts = text.wholeMatch(of: /(?s)([A-Z][a-z]{2} [ 0-9][0-9]) ([0-9:]{8}) \S+ ([^\[:\s][^\[:]*)(?:\[[0-9]+\])?: ?(.*)/) {
            self.init(day: String(parts.1), time: String(parts.2), program: String(parts.3), message: String(parts.4))
        } else {
            self.init(day: "", time: "", program: "", message: text)
        }
    }
}

extension ProxmoxClient {
    /// - Parameter mark: where to go on from.
    ///
    /// Without a mark nor a date, it starts with the last lines. For one service it starts at the very beginning: give it a date.
    public func journal(of node: Node.ID, _ query: JournalQuery, after mark: JournalPage.Mark? = nil) async throws(ProxmoxError) -> JournalPage {
        if let service = query.service { return try await journal(of: service, on: node, query, after: mark) }
        var parameters: Parameters = [:]
        if case .cursor(let cursor)? = mark { parameters["startcursor"] = cursor } else { parameters["since"] = query.since.map(Self.seconds) }
        parameters["until"] = query.until.map(Self.seconds)
        if parameters.isEmpty { parameters["lastentries"] = "500" }

        var lines = try await api.printout(["nodes", node, "journal"], parameters).elements().map { line throws(ProxmoxError) in try line.decodeIfPresent() ?? "" as String }
        // The first and the last say where the page starts and ends. An empty page may have one of them, or none.
        let cursors = lines.filter(Self.isCursor)
        lines.removeAll(where: Self.isCursor)
        return JournalPage(lines: lines.map(JournalLine.init), end: cursors.last.map(JournalPage.Mark.cursor) ?? mark ?? .start)
    }

    /// Proxmox reads that one from its beginning, and counts the lines.
    private func journal(of service: HostService.ID, on node: Node.ID, _ query: JournalQuery, after mark: JournalPage.Mark?) async throws(ProxmoxError) -> JournalPage {
        let read = if case .count(let count)? = mark { count } else { 0 }
        var parameters: Parameters = ["service": service, "start": String(read), "limit": "50000"]
        let clock = Date.VerbatimFormatStyle(
            format: "\(year: .padded(4))-\(month: .twoDigits)-\(day: .twoDigits) \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits):\(second: .twoDigits)",
            timeZone: query.zone, calendar: Calendar(identifier: .gregorian)
        )
        parameters["since"] = query.since?.formatted(clock)
        parameters["until"] = query.until?.formatted(clock)
        let lines = try await api.call(.get, ["nodes", node, "syslog"], parameters).elements().map { line throws(ProxmoxError) in try line["t"].decodeIfPresent() ?? "" as String }
        // What it says when there is nothing, itself or through systemd.
        let written = lines.filter { $0 != "no content" && $0 != "-- No entries --" }
        return JournalPage(lines: written.map(JournalLine.init), end: .count(read + written.count))
    }

    private static func seconds(_ date: Date) -> String { String(Int(date.timeIntervalSince1970)) }

    /// `s=4f2e…;i=1a2b;b=…;m=…;t=…;x=…`
    private static func isCursor(_ line: String) -> Bool { line.wholeMatch(of: /s=[0-9a-f]+;i=[0-9a-f]+;[a-z0-9=;]+/) != nil }
}
