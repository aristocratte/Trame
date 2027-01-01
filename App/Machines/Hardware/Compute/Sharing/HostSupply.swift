import ProxmoxKit

/// What a host has to share out, and how much of it the other machines have been given.
nonisolated struct HostSupply: Equatable, Sendable {
    let good: HostGood
    /// `nil` when the host does not answer: nobody knows what it has.
    let total: Double?
    /// The other machines that are on, biggest share first. One that is off has been given nothing for now.
    let others: [Share]

    struct Share: Equatable, Sendable, Identifiable {
        let id: Machine.ID
        let name: String
        let amount: Double
    }

    var givenToOthers: Double { others.reduce(0) { $0 + $1.amount } }

    /// Below zero when more is promised than there is. Proxmox allows it.
    func left(after amount: Double) -> Double? {
        total.map { $0 - givenToOthers - amount }
    }

    /// What one machine may ask for. Proxmox refuses one that alone has more threads than its host, and lets memory go past what there is.
    var allowed: ClosedRange<Double> {
        let least = good.least
        switch good {
        case .threads(let several):
            // As many as Proxmox can count, when nobody knows what the host has.
            return least...max(least, ((total ?? 8192) / Double(several)).rounded(.down) * Double(several))
        case .memory:
            return least...Double(1 << 50)
        }
    }
}

extension HostSupply {
    init(of good: HostGood, for machine: Machine, in snapshot: ClusterSnapshot) {
        self.good = good
        let load: Node.Load? = snapshot.nodes.first { $0.id == machine.node }.flatMap { node in
            if case .online(let load) = node.state { load } else { nil }
        }
        let amount: (Machine.Limits) -> Double
        switch good {
        case .threads:
            total = load.map { Double($0.cores) }
            amount = { $0.cores }
        case .memory:
            total = load.map { Double($0.memory.total) }
            amount = { Double($0.memory) }
        }
        others = snapshot.machines
            .filter { $0.node == machine.node && $0.id != machine.id && $0.load != nil }
            .map { Share(id: $0.id, name: $0.name, amount: amount($0.limits)) }
            .sorted { ($1.amount, $0.id) < ($0.amount, $1.id) }
    }
}
