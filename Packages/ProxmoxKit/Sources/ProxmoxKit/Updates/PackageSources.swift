import Foundation

/// Where a host gets its packages, as the files of `/etc/apt` say. Goes back with a change, so that Proxmox refuses it if they have been changed since.
public struct PackageSources: Hashable, Sendable {
    public let sources: [PackageSource]
    /// Those Proxmox knows by name, and adds by itself.
    public let offers: [SourceOffer]
    /// Files that make no sense. Nothing they say is used.
    public let unreadable: [UnreadableFile]
    /// Files that apt leaves aside because of their name, which is how one is put away: `ceph.list.before-20260914`.
    public let skipped: [String]
    let digest: String

    public struct UnreadableFile: Hashable, Sendable, Identifiable {
        public let path: String
        public let reason: String
        public var id: String { path }

        public init(path: String, reason: String) { (self.path, self.reason) = (path, reason) }
    }

    public init(sources: [PackageSource], offers: [SourceOffer], unreadable: [UnreadableFile] = [], skipped: [String] = [], digest: String = "") {
        (self.sources, self.offers, self.unreadable, self.skipped, self.digest) = (sources, offers, unreadable, skipped, digest)
    }

    /// Whether something newer of Proxmox itself can come from one of them.
    public var bringsProxmox: Bool { offers.contains { $0.isOn == true && !$0.isCeph } }
}

/// One line of those files, or one paragraph.
public struct PackageSource: Hashable, Sendable, Identifiable {
    /// `/etc/apt/sources.list`
    public let file: String
    /// Its rank in the file, from 0.
    public let index: Int
    /// `http://security.debian.org/debian-security`
    public let addresses: [String]
    /// `bookworm-security`
    public let suites: [String]
    /// `main`, `pve-no-subscription`
    public let components: [String]
    public let isOn: Bool
    /// `Debian`, `Proxmox`. `nil` when Proxmox does not know who it is.
    public let origin: String?
    /// What Proxmox finds wrong with it.
    public let remarks: [String]

    public var id: String { "\(file) \(index)" }

    public init(file: String, index: Int, addresses: [String], suites: [String], components: [String], isOn: Bool, origin: String?, remarks: [String] = []) {
        (self.file, self.index, self.addresses, self.suites, self.components) = (file, index, addresses, suites, components)
        (self.isOn, self.origin, self.remarks) = (isOn, origin, remarks)
    }

    /// Without one, it turns down whoever asks, and the whole search fails with it.
    public var needsSubscription: Bool { addresses.contains { URL(string: $0)?.host() == "enterprise.proxmox.com" } }
}

/// A source of Proxmox itself.
public struct SourceOffer: Hashable, Sendable, Identifiable {
    /// `no-subscription`, `ceph-squid-enterprise`
    public let handle: String
    /// `nil` when no file says anything about it.
    public let isOn: Bool?

    public var id: String { handle }

    public init(handle: String, isOn: Bool?) { (self.handle, self.isOn) = (handle, isOn) }

    public var isCeph: Bool { handle.hasPrefix("ceph-") }
    public var needsSubscription: Bool { handle == "enterprise" || handle.hasSuffix("-enterprise") }

    /// The one that brings the same without a subscription.
    public var free: SourceOffer { SourceOffer(handle: handle == "enterprise" ? "no-subscription" : handle.replacing(/-enterprise$/, with: "-no-subscription"), isOn: nil) }
}

extension ProxmoxClient {
    public func packageSources(of node: Node.ID) async throws(ProxmoxError) -> PackageSources {
        try PackageSources(answer: await api.call(.get, ["nodes", node, "apt", "repositories"]))
    }

    public func turn(_ source: PackageSource, on isOn: Bool, of node: Node.ID, among known: PackageSources) async throws(ProxmoxError) {
        try await api.call(.post, ["nodes", node, "apt", "repositories"], ["path": source.file, "index": String(source.index), "enabled": isOn ? "1" : "0", "digest": known.digest])
    }

    /// One that is written and switched off is switched on again.
    public func add(_ offer: SourceOffer, to node: Node.ID) async throws(ProxmoxError) {
        try await api.call(.put, ["nodes", node, "apt", "repositories"], ["handle": offer.handle])
    }
}

extension PackageSources {
    fileprivate init(answer: Payload) throws(ProxmoxError) {
        // Said apart from the sources, about the one of that rank in that file.
        var (origins, remarks): ([String: String], [String: [String]]) = ([:], [:])
        for info in try answer["infos"].elements() {
            let (path, index, message): (String, String, String) = (try info["path"].decode(), try info["index"].decode(), try info["message"].decodeIfPresent() ?? "")
            switch try info["kind"].decode() as String {
            case "origin": origins["\(path) \(index)"] = message
            case "warning", "ignore-pre-upgrade-warning": remarks["\(path) \(index)", default: []].append(message)
            default: break
            }
        }
        var sources: [PackageSource] = []
        for file in try answer["files"].elements() {
            let path: String = try file["path"].decode()
            for (index, entry) in try file["repositories"].elements().enumerated() {
                let id = "\(path) \(index)"
                sources.append(PackageSource(
                    file: path, index: index, addresses: try entry["URIs"].texts(), suites: try entry["Suites"].texts(), components: try entry["Components"].texts(),
                    isOn: try entry["Enabled"].decode(), origin: origins[id].flatMap { $0.isEmpty || $0 == "Other" ? nil : $0 }, remarks: remarks[id] ?? []
                ))
            }
        }
        let faults = try answer["errors"].elements().map { fault throws(ProxmoxError) in UnreadableFile(path: try fault["path"].decode(), reason: try fault["error"].decode()) }
        self.init(
            sources: sources,
            offers: try answer["standard-repos"].elements().map { offer throws(ProxmoxError) in SourceOffer(handle: try offer["handle"].decode(), isOn: try offer["status"].decodeIfPresent()) },
            unreadable: faults.filter { $0.reason != "invalid extension" },
            skipped: faults.filter { $0.reason == "invalid extension" }.map(\.path),
            digest: try answer["digest"].decode()
        )
    }
}
