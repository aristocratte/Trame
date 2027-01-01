import Foundation

extension ProxmoxClient {
    public func snapshot() async throws(ProxmoxError) -> ClusterSnapshot {
        try ClusterSnapshot(resources: await api.call(.get, ["cluster", "resources"]))
    }
}

extension ClusterSnapshot {
    /// Reads the one list in which Proxmox mixes nodes, machines and storages.
    init(resources: Payload) throws(ProxmoxError) {
        var nodes: [Node] = []
        var machines: [Machine] = []
        var storages: [Storage] = []

        for resource in try resources.elements() {
            let type = String(loose: resource["type"].value) ?? ""
            if let kind = Machine.Kind(rawValue: type) {
                machines.append(try Machine(resource: resource, kind: kind))
            } else if type == "node" {
                nodes.append(try Node(resource: resource))
            } else if type == "storage" {
                storages.append(try Storage(resource: resource))
            }
            // Pools, SDN zones and whatever a later version adds are not shown.
        }

        self.init(
            nodes: nodes.sorted(using: KeyPathComparator(\.id, comparator: .localizedStandard)),
            machines: machines.sorted { $0.id < $1.id },
            storages: Self.mergingShared(storages).sorted(using: [
                KeyPathComparator(\.name, comparator: .localizedStandard),
                KeyPathComparator(\.node, comparator: .localizedStandard),
            ])
        )
    }

    /// Proxmox lists a shared storage once per node. The entry kept is one where it is mounted, and always the same one.
    private static func mergingShared(_ storages: [Storage]) -> [Storage] {
        let byPreference = storages.sorted { ($0.usage == nil ? 1 : 0, $0.node) < ($1.usage == nil ? 1 : 0, $1.node) }
        return Array(Dictionary(byPreference.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }).values)
    }
}

extension Node {
    fileprivate init(resource: Payload) throws(ProxmoxError) {
        let status: String = try resource["status"].decode()
        self.init(
            id: try resource["node"].decode(),
            state: status == "online" ? .online(try Load(resource: resource)) : .offline
        )
    }
}

extension Node.Load {
    fileprivate init(resource: Payload) throws(ProxmoxError) {
        // Without the Sys.Audit privilege, Proxmox says that the node is online and nothing more.
        if resource["cpu"].isAbsent, resource["maxcpu"].isAbsent {
            let hidden = Usage(used: 0, total: 0)
            self.init(processor: 0, cores: 0, memory: hidden, systemDisk: hidden, uptime: .zero)
            return
        }
        self.init(
            processor: try resource["cpu"].decodeShare(),
            cores: try resource["maxcpu"].decode(),
            memory: Usage(used: try resource["mem"].decode(), total: try resource["maxmem"].decode()),
            systemDisk: Usage(used: try resource["disk"].decode(), total: try resource["maxdisk"].decode()),
            uptime: try resource["uptime"].decode()
        )
    }
}

extension Machine {
    fileprivate init(resource: Payload, kind: Kind) throws(ProxmoxError) {
        let id: Int = try resource["vmid"].decode()
        let tags: String = try resource["tags"].decodeIfPresent() ?? ""
        self.init(
            id: id,
            node: try resource["node"].decode(),
            kind: kind,
            // Proxmox knows nothing but the number of a machine it has just created or whose node is away.
            name: try resource["name"].decodeIfPresent() ?? "\(kind.shortName) \(id)",
            state: try State(resource: resource, kind: kind),
            limits: Limits(
                cores: try resource["maxcpu"].decodeIfPresent() ?? 0,
                memory: try resource["maxmem"].decodeIfPresent() ?? 0,
                disk: try resource["maxdisk"].decodeIfPresent() ?? 0
            ),
            tags: tags.split { $0 == ";" || $0 == "," || $0.isWhitespace }.map(String.init),
            lock: try resource["lock"].decodeIfPresent()
        )
    }
}

extension Machine.Kind {
    fileprivate var shortName: String {
        switch self {
        case .virtualMachine: "VM"
        case .container: "CT"
        }
    }
}

extension Machine.State {
    fileprivate init(resource: Payload, kind: Machine.Kind) throws(ProxmoxError) {
        if try resource["template"].decodeIfPresent() ?? false {
            self = .template
            return
        }
        switch try resource["status"].decodeIfPresent() ?? "unknown" {
        case "stopped": self = .stopped
        case "unknown": self = .unknown
        case "paused": self = .paused(try Machine.Load(resource: resource, kind: kind))
        // Also `prelaunch` or `io-error`: the process is there and holds its memory.
        default: self = .running(try Machine.Load(resource: resource, kind: kind))
        }
    }
}

extension Machine.Load {
    fileprivate init(resource: Payload, kind: Machine.Kind) throws(ProxmoxError) {
        let memory: Int64 = try resource["mem"].decode()
        self.init(
            processor: try resource["cpu"].decodeShare(),
            memory: memory,
            memoryOnHost: try resource["memhost"].decodeIfPresent() ?? memory,
            // A virtual machine always says 0.
            disk: kind == .container ? try resource["disk"].decodeIfPresent() : nil,
            uptime: try resource["uptime"].decode(),
            received: try resource["netin"].decode(),
            sent: try resource["netout"].decode()
        )
    }
}

extension Storage {
    fileprivate init(resource: Payload) throws(ProxmoxError) {
        let name: String = try resource["storage"].decode()
        let node: String = try resource["node"].decode()
        let isShared: Bool = try resource["shared"].decodeIfPresent() ?? false
        let status: String = try resource["status"].decode()
        let content: String = try resource["content"].decodeIfPresent() ?? ""
        self.init(
            id: isShared ? name : "\(node)/\(name)",
            name: name,
            node: node,
            isShared: isShared,
            usage: status == "available"
                ? Usage(used: try resource["disk"].decode(), total: try resource["maxdisk"].decode())
                : nil,
            accepts: Set(content.split(separator: ",").map { Volume.Kind(content: String($0)) })
        )
    }
}
