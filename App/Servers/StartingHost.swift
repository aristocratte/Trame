import ProxmoxKit

/// A host that has just been switched on lists what it holds before it has looked at any of it: its machines by their number alone, its storages without their size.
nonisolated extension ClusterSnapshot {
    func isStarting(_ id: Node.ID) -> Bool {
        guard let load = nodes.first(where: { $0.id == id })?.load, load.uptime < .seconds(300) else { return false }
        return machines.allSatisfy { $0.node != id || $0.state == .unknown } && storages.allSatisfy { $0.node != id || $0.usage == nil }
    }

    /// With what was known of the machines it only gives the number of. Those of a host that is away keep their name the same way.
    func recalling(_ earlier: ClusterSnapshot?) -> ClusterSnapshot {
        let machines = machines.map { machine in
            guard machine.state == .unknown, let known = earlier?.machine(machine.id), known.kind == machine.kind else { return machine }
            return Machine(id: machine.id, node: machine.node, kind: machine.kind, name: known.name, state: .unknown, limits: known.limits, tags: known.tags, lock: machine.lock)
        }
        return ClusterSnapshot(nodes: nodes, machines: machines, storages: storages)
    }
}

/// A machine is listed by its number alone until Proxmox has looked at it, ten seconds after it was made.
nonisolated extension Machine {
    var isUndescribed: Bool { state == .unknown && limits.memory == 0 }

    /// As its configuration says, `nil` while that is still being written.
    func described(by configuration: Configuration) -> Machine? {
        let name = configuration[.name(of: kind)]
        if name.isEmpty { return nil }
        let limits = Limits(cores: Double(configuration.threads(of: kind)), memory: configuration[.memory], disk: 0)
        return Machine(id: id, node: node, kind: kind, name: name, state: state, limits: limits, tags: configuration[.tags], lock: lock)
    }

    func named(_ name: String) -> Machine { Machine(id: id, node: node, kind: kind, name: name, state: state, limits: limits, tags: tags, lock: lock) }
}

nonisolated extension Configuration {
    /// How many it may keep busy. None is said of a container that has all those of its host.
    func threads(of kind: Machine.Kind) -> Int { kind == .container ? self[.cores] ?? 0 : self[.sockets] * (self[.cores] ?? 1) }
}
