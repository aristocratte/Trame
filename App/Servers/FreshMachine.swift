import ProxmoxKit

/// A machine as it has just become. Proxmox only looks at its machines every ten seconds: until then it lists them as they were, and a new one by its number alone.
nonisolated struct FreshMachine {
    let machine: Machine
    /// By then, Proxmox has looked again: whatever it says is the truth.
    private let end: ContinuousClock.Instant

    init(_ machine: Machine, for duration: Duration = .seconds(15)) {
        self.machine = machine
        end = .now + duration
    }

    /// Whether the list has yet to catch up.
    func isAhead(of listed: Machine) -> Bool {
        guard .now < end else { return false }
        return listed.state == .unknown || listed.name != machine.name || (listed.load != nil) != (machine.load != nil)
    }
}

nonisolated extension Machine {
    func turned(on isOn: Bool) -> Machine {
        // Nobody has measured it yet.
        let load = Load(processor: 0, memory: 0, memoryOnHost: 0, disk: nil, uptime: .zero, received: 0, sent: 0)
        return Machine(id: id, node: node, kind: kind, name: name, state: isOn ? .running(load) : .stopped, limits: limits, tags: tags, lock: lock)
    }

    /// The same, held by Proxmox while it does something to it.
    func held(by lock: String?) -> Machine {
        Machine(id: id, node: node, kind: kind, name: name, state: state, limits: limits, tags: tags, lock: lock)
    }
}

nonisolated extension ClusterSnapshot {
    /// - Parameter known: machines better known than they are listed, or not listed at all.
    func knowing(_ known: [Machine]) -> ClusterSnapshot {
        if known.isEmpty { return self }
        let better = Dictionary(known.map { ($0.id, $0) }) { $1 }
        let others = machines.filter { better[$0.id] == nil }
        return ClusterSnapshot(nodes: nodes, machines: (others + better.values).sorted { $0.id < $1.id }, storages: storages)
    }
}
