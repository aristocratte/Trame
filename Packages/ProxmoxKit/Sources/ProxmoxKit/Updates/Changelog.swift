import Foundation

/// What has changed in a package, version by version, the last one first.
public struct Changelog: Hashable, Sendable {
    /// Empty when the same source was only built again.
    public let entries: [Entry]

    public struct Entry: Hashable, Sendable {
        public let version: DebianVersion
        public fileprivate(set) var date: Date?
        public fileprivate(set) var changes: [Change]

        public init(version: DebianVersion, date: Date?, changes: [Change]) { (self.version, self.date, self.changes) = (version, date, changes) }
    }

    public struct Change: Hashable, Sendable {
        /// 0 for a change, 1 for what it is made of.
        public let depth: Int
        public let text: String

        public init(depth: Int = 0, _ text: String) { (self.depth, self.text) = (depth, text) }
    }

    public init(entries: [Entry]) { self.entries = entries }

    /// The flaws it closes, by the number everybody knows them by: `CVE-2026-1234`. In the order they are told.
    public var flaws: [String] {
        var seen: Set<String> = []
        return entries.flatMap(\.changes).flatMap { $0.text.matches(of: /CVE-[0-9]{4}-[0-9]{4,}/) }.map { String($0.0) }.filter { seen.insert($0).inserted }
    }
}

extension Changelog {
    /// Reads the format of Debian:
    ///
    ///     openssl (3.0.22-1~deb12u2) bookworm-security; urgency=medium
    ///
    ///       * Fix out of bounds read
    ///         in the parser (CVE-2026-1234).
    ///
    ///      -- Somebody <somebody@debian.org>  Mon, 24 Aug 2026 11:08:11 +0200
    static func entries(in text: String) -> [Entry] {
        var entries: [Entry] = []
        // Whether a line goes on with the change above it.
        var continues = false
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            if let header = line.firstMatch(of: /^[a-z0-9][a-z0-9+.\-]* \(([^)\s]+)\)[^;]*;/) {
                entries.append(Entry(version: DebianVersion(String(header.1)), date: nil, changes: []))
                continues = false
            }
            // Before the first one, apt may say something of its own.
            guard var entry = entries.popLast() else { continue }
            defer { entries.append(entry) }
            let words = line.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix(" -- ") {
                entry.date = line.firstMatch(of: /[0-9]{1,2} [A-Z][a-z]{2} [0-9]{4} [0-9:]{8}/).flatMap { try? Date(String($0.0), strategy: Self.date) }
            } else if words.isEmpty || !line.hasPrefix(" ") {
                continues = false
            } else if let item = words.wholeMatch(of: /([*+\-]) +(.+)/) {
                entry.changes.append(Change(depth: item.1 == "*" ? 0 : 1, String(item.2)))
                continues = true
            } else if continues, let last = entry.changes.popLast() {
                entry.changes.append(Change(depth: last.depth, "\(last.text) \(words)"))
            } else {
                entry.changes.append(Change(words))
                continues = true
            }
        }
        return entries
    }

    /// Those that are newer than what is installed.
    static func news(in entries: [Entry], for family: UpdateFamily) -> [Entry] {
        // Some packages are not numbered like their source, and a new one has nothing before it: only the last entry is about them for sure.
        guard let installed = family.installed, let start = entries.firstIndex(where: { $0.version == family.lead.available.source }) else { return Array(entries.prefix(1)) }
        return Array(entries[start...].prefix { $0.version > installed.source })
    }

    /// `24 Aug 2026 11:08:11`, where its author was.
    private static let date = Date.ParseStrategy(
        format: "\(day: .defaultDigits) \(month: .abbreviated) \(year: .defaultDigits) \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits):\(second: .twoDigits)",
        locale: Locale(identifier: "en_US_POSIX"), timeZone: .gmt
    )
}
