import Foundation

/// A storage as it is set up for the whole cluster: where it really is, and what may be put on it.
public struct StorageDefinition: Hashable, Sendable, Identifiable {
    /// `local-lvm`
    public let id: String
    /// `dir`, `nfs`, `zfspool`…
    public let kind: String
    public var isOn = true
    /// By the names of Proxmox: `images`, `rootdir`, `backup`, `iso`, `vztmpl`, `snippets`, `import`.
    public var contents: Set<String> = []
    /// The hosts that see it. Empty: all of them.
    public var nodes: Set<Node.ID> = []
    /// The same on every host, by itself. Proxmox shares nothing.
    public var isShared = false
    /// `nil`: every backup is kept.
    public var retention: Retention?
    /// What is particular to its kind: `path`, `server`, `export`…
    public var options: [String: String] = [:]
    let digest: String?

    public init(id: String, kind: String) { (self.id, self.kind, digest) = (id, kind, nil) }

    /// Those that cannot change once the storage is there: it would be another one.
    public static let fixed: Set = ["path", "server", "export", "share", "vgname", "thinpool", "base", "portal", "target", "datastore", "pool", "fs-name"]
}

extension StorageDefinition {
    private static let common: Set = ["storage", "type", "disable", "content", "nodes", "shared", "prune-backups", "digest"]

    init(entry: Payload) throws(ProxmoxError) {
        (id, kind, digest) = (try entry["storage"].decode(), try entry["type"].decode(), try entry["digest"].decodeIfPresent())
        func list(_ name: String) throws(ProxmoxError) -> Set<String> { Set((try entry[name].decodeIfPresent() ?? "").split(separator: ",").map(String.init)) }
        isOn = !(try entry["disable"].decodeIfPresent() ?? false)
        (contents, nodes) = (try list("content").subtracting(["none"]), try list("nodes"))
        isShared = try entry["shared"].decodeIfPresent() ?? false
        let kept: String? = try entry["prune-backups"].decodeIfPresent()
        retention = kept.flatMap { let retention = Retention(Fields($0)); return retention.keepsAll ? nil : retention }
        for (name, value) in entry.fields where !Self.common.contains(name) { options[name] = String(loose: value.value) }
    }

    /// All that can change, spelled for Proxmox.
    private var settings: [String: String] {
        var settings = options.filter { !$0.value.isEmpty }
        settings["content"] = contents.isEmpty ? "none" : contents.sorted().joined(separator: ",")
        settings["nodes"] = nodes.isEmpty ? nil : nodes.sorted().joined(separator: ",")
        settings["disable"] = isOn ? nil : "1"
        settings["shared"] = isShared ? "1" : nil
        settings["prune-backups"] = retention?.text
        return settings
    }

    func creation(password: String?) -> Parameters {
        var parameters: Parameters = ["storage": id, "type": kind]
        for (name, value) in settings.sorted(by: { $0.key < $1.key }) { parameters[name] = value }
        parameters["password"] = password
        return parameters
    }

    /// Only what differs. A password that is not given stays as it is.
    func change(from old: StorageDefinition, password: String?) -> Parameters {
        let (before, after) = (old.settings, settings)
        var parameters: Parameters = [:]
        for (name, value) in after.sorted(by: { $0.key < $1.key }) where before[name] != value && !Self.fixed.contains(name) { parameters[name] = value }
        parameters["delete"] = Set(before.keys.filter { after[$0] == nil && !Self.fixed.contains($0) }).listed
        parameters["password"] = password
        if !parameters.isEmpty { parameters["digest"] = old.digest }
        return parameters
    }
}

extension ProxmoxClient {
    public func storageDefinitions() async throws(ProxmoxError) -> [StorageDefinition] {
        try await api.call(.get, ["storage"]).elements().map(StorageDefinition.init(entry:)).sorted(using: KeyPathComparator(\.id, comparator: .localizedStandard))
    }

    /// Proxmox tries it first, on the host that answers.
    ///
    /// - Parameter password: of a share or of a backup server. Proxmox keeps it for itself.
    public func add(_ storage: StorageDefinition, password: String?) async throws(ProxmoxError) {
        try await api.call(.post, ["storage"], storage.creation(password: password))
    }

    public func change(_ storage: StorageDefinition, to new: StorageDefinition, password: String?) async throws(ProxmoxError) {
        let change = new.change(from: storage, password: password)
        if !change.isEmpty { try await api.call(.put, ["storage", storage.id], change) }
    }

    /// Proxmox forgets it. Nothing that is on it is deleted.
    public func removeStorage(_ id: StorageDefinition.ID) async throws(ProxmoxError) {
        try await api.call(.delete, ["storage", id])
    }

    /// What a host finds that a storage of this kind could be: the shares of a server, its own volume groups.
    ///
    /// - Parameter query: what it takes to ask: `server`, `username`, `password`, `portal`, `vg`…
    public func candidates(for kind: String, _ query: [String: String], seenFrom node: Node.ID) async throws(ProxmoxError) -> [String] {
        let answers = ["nfs": "path", "cifs": "share", "pbs": "store", "iscsi": "target", "lvm": "vg", "lvmthin": "lv", "zfspool": "pool"]
        guard let name = answers[kind] else { return [] }
        var parameters: Parameters = [:]
        for (name, value) in query.sorted(by: { $0.key < $1.key }) where !value.isEmpty { parameters[name] = value }
        return try await api.call(.get, ["nodes", node, "scan", kind == "zfspool" ? "zfs" : kind], parameters).elements().map { entry throws(ProxmoxError) in try entry[name].decode() }
    }
}
