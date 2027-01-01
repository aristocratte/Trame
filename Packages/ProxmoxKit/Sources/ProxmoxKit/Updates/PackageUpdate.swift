import Foundation

/// A package of a host that something newer exists for.
public struct PackageUpdate: Hashable, Sendable, Identifiable {
    /// `libssl3`
    public let name: String
    /// What it is, in the English of its authors: `Secure Sockets Layer toolkit - shared libraries`.
    public let summary: String
    /// Who makes it: `Proxmox`, `Debian`, `Tailscale`.
    public let origin: String
    /// `nil` for one that comes along with another: each kernel is a package of its own.
    public let installed: DebianVersion?
    public let available: DebianVersion

    public var id: String { name }

    public init(name: String, summary: String = "", origin: String, installed: DebianVersion?, available: DebianVersion) {
        (self.name, self.summary, self.origin, self.installed, self.available) = (name, summary, origin, installed, available)
    }

    /// A new kernel only runs once the host has restarted.
    public var isKernel: Bool { name.wholeMatch(of: /(pve|proxmox)-kernel-[0-9].*/) != nil }
}

/// Packages made of the same source: they change together, and for the same reasons.
public struct UpdateFamily: Hashable, Sendable, Identifiable {
    /// The one the others are named after comes first.
    public let packages: [PackageUpdate]

    public var id: String { lead.name }
    public var lead: PackageUpdate { packages[0] }
    public var isKernel: Bool { packages.contains(where: \.isKernel) }
    /// Of those that are there already.
    public var installed: DebianVersion? { packages.compactMap(\.installed).first }

    /// Whose changelog to ask for, the best first. That of a signed kernel only says that it was signed: the one it was made from is beside it.
    var storytellers: [String] { packages.filter { $0.isKernel && $0.name.hasSuffix("-signed") }.map { $0.name.replacing(/-signed$/, with: "") } + [lead.name] }

    /// Proxmox does not say what a package is made of. Two that come from the same place, and go from the same version to the same version, have never been two things.
    /// One that is new goes with those that reach its version: a kernel comes with the package that asks for it.
    public static func families(of updates: [PackageUpdate]) -> [UpdateFamily] {
        struct Goal: Hashable {
            let origin: String
            let available: DebianVersion
        }
        return Dictionary(grouping: updates) { Goal(origin: $0.origin, available: $0.available) }.values.flatMap { reaching in
            var steps = Dictionary(grouping: reaching, by: \.installed)
            if steps.count == 2, let new = steps[nil], let (installed, others) = steps.first(where: { $0.key != nil }) { steps = [installed: others + new] }
            return steps.values.map { UpdateFamily(packages: ordered($0)) }
        }.sorted { $0.id < $1.id }
    }

    /// `systemd` is in the name of `libsystemd0` and `libpam-systemd`: the family is known by that name.
    private static func ordered(_ packages: [PackageUpdate]) -> [PackageUpdate] {
        func renown(_ package: PackageUpdate) -> Int {
            let root = package.name.replacing(/^lib/, with: "").replacing(/[0-9.\-]+$/, with: "")
            return packages.count { $0.name != package.name && $0.name.contains(root) }
        }
        return packages.map { (package: $0, order: (-renown($0), $0.name.hasPrefix("lib") ? 1 : 0, $0.name.count, $0.name)) }.sorted { $0.order < $1.order }.map(\.package)
    }
}

extension ProxmoxClient {
    /// As of the last search.
    public func updates(of node: Node.ID) async throws(ProxmoxError) -> [PackageUpdate] {
        try await api.call(.get, ["nodes", node, "apt", "update"]).elements().map { entry throws(ProxmoxError) in
            PackageUpdate(
                name: try entry["Package"].decode(), summary: try entry["Title"].decodeIfPresent() ?? "", origin: try entry["Origin"].decodeIfPresent() ?? "",
                installed: (try entry["OldVersion"].decodeIfPresent()).map(DebianVersion.init), available: DebianVersion(try entry["Version"].decode())
            )
        }
    }

    /// Asks every source what it has. A host also does it by itself, once a day.
    public func searchUpdates(for node: Node.ID) async throws(ProxmoxError) -> TaskID {
        try TaskID(parsing: await api.call(.post, ["nodes", node, "apt", "update"]).decode())
    }

    /// When the last search that went well ended, whoever asked for it. `nil` when the host remembers none.
    public func lastUpdateSearch(for node: Node.ID) async throws(ProxmoxError) -> Date? {
        try await tasks(at: ["nodes", node, "tasks"], ["typefilter": "aptupdate", "limit": "20"]).lazy.compactMap(\.goodEnd).first
    }

    /// What has changed since the version that is installed. The host asks whoever makes the package: it takes a second or two.
    public func changelog(of family: UpdateFamily, on node: Node.ID) async throws(ProxmoxError) -> Changelog {
        var refusal = ""
        for name in family.storytellers {
            let text: String = try await api.call(.get, ["nodes", node, "apt", "changelog"], ["name": name, "version": family.lead.available.text]).decodeIfPresent() ?? ""
            let entries = Changelog.entries(in: text)
            if !entries.isEmpty { return Changelog(entries: Changelog.news(in: entries, for: family)) }
            // The words of apt then come in place of the changelog, with its code at the end: `RC: 100`.
            refusal = text.replacing(/\s*RC: [0-9]+\s*$/, with: "")
        }
        throw .rejected(refusal)
    }
}

extension TaskRecord {
    /// When it ended, if it did what it was asked.
    public var goodEnd: Date? {
        guard case .ended(let end, let outcome) = state else { return nil }
        if case .failed = outcome { return nil }
        return end
    }
}
