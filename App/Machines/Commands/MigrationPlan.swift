import ProxmoxKit

/// A machine about to go to another host: where it can go, what holds it back, and where its disks go.
nonisolated struct MigrationPlan {
    let machine: Machine
    /// Those that follow it.
    let disks: [Disk]
    let snapshot: ClusterSnapshot
    /// What Proxmox says about it, `nil` as long as it has not answered or when it has nothing to say.
    var outlook: MigrationOutlook?
    /// The host chosen, even if it turns out that it cannot take the machine.
    var chosen: Node.ID?
    /// The storages chosen over there, by those the disks are on here.
    var moves: [String: String] = [:]

    var isOn: Bool { machine.load != nil }
    var nodes: [Node] { snapshot.nodes.filter { $0.id != machine.node } }

    /// Of the disks that the other hosts cannot reach where they are.
    var localSize: Int64 { localDisks.compactMap(\.size).reduce(0, +) }

    /// Where these are.
    var localStorages: [String] { Set(localDisks.compactMap(\.storage)).sorted() }

    private var localDisks: [Disk] {
        let shared = Set(snapshot.storages.filter(\.isShared).map(\.name))
        return disks.filter { !shared.contains($0.storage ?? "") }
    }

    /// The host chosen as long as it can take the machine in, the first that can otherwise.
    var destination: Node.ID? {
        let possible = nodes.filter { $0.isOnline && missing(on: $0.id).isEmpty }.map(\.id)
        return possible.first { $0 == chosen } ?? possible.first
    }

    /// What a host lacks to take the machine in.
    func missing(on node: Node.ID) -> [String] {
        let told = outlook?.missing[node] ?? []
        // While it runs, Proxmox copies its disks to whatever storage it is given. Otherwise each arrives on the storage of the same name.
        if canChooseStorages { return places(on: node).isEmpty && !localStorages.isEmpty ? localStorages : told.filter { !localStorages.contains($0) } }
        let there = Set(snapshot.storages.filter { $0.isShared || $0.node == node }.map(\.name))
        return Set(told).union(Set(disks.compactMap(\.storage)).subtracting(there)).sorted()
    }

    var canChooseStorages: Bool { machine.kind == .virtualMachine && isOn }

    /// The storages of a host that take its disks.
    func places(on node: Node.ID) -> [Storage] {
        let kind: Volume.Kind = machine.kind == .container ? .containerDisk : .virtualMachineDisk
        return snapshot.storages.filter { $0.accepts.contains(kind) && $0.usage != nil && ($0.isShared || $0.node == node) }
    }

    /// Where the disks of a storage go: as chosen, on the one of the same name, or where there is the most room.
    func place(of storage: String, on node: Node.ID) -> String? {
        let places = places(on: node)
        return [moves[storage], storage].compactMap(\.self).first { name in places.contains { $0.name == name } }
            ?? places.max { ($0.usage?.free ?? 0) < ($1.usage?.free ?? 0) }?.name
    }

    /// Plugged into this host, and so into nothing over there.
    var isHeldBack: Bool { outlook.map { !$0.devices.isEmpty || $0.disc != nil } ?? false }

    /// `nil` as long as Proxmox would say no.
    var job: MachineJob? {
        guard let destination, !isHeldBack else { return nil }
        let places = localStorages.map { ($0, canChooseStorages ? place(of: $0, on: destination) ?? $0 : $0) }
        return .migrate(to: destination, whileRunning: isOn, localDisks: places.isEmpty ? nil : Dictionary(uniqueKeysWithValues: places))
    }
}
