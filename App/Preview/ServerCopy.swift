import Foundation
import ProxmoxKit

/// The server as the copy leaves it: what it answered on 27 December, and what has been done here since.
nonisolated struct ServerCopy: Sendable {
    var machines: [Machine.ID: MachineCopy]
    var storages: StorageCopies

    func machine(_ id: Machine.ID, _ kind: Machine.Kind) throws(ProxmoxError) -> MachineCopy {
        guard let machine = machines[id], machine.kind == kind else {
            throw .rejected("Configuration file 'nodes/\(RecordedServer.node)/\(kind == .container ? "lxc" : "qemu-server")/\(id).conf' does not exist")
        }
        return machine
    }

    /// The lowest number nobody has.
    var nextMachineID: Machine.ID { (100...).first { machines[$0] == nil } ?? 100 }

    /// Says why Proxmox would not give this number to a machine it is about to `create`, or to `restore`.
    func checkIsFree(_ id: Machine.ID, for kind: Machine.Kind, to verb: String) throws(ProxmoxError) {
        if let fault = ProxmoxCatalog.fault(inNumber: id) { throw .invalid("vmid", fault) }
        guard let taken = machines[id] else { return }
        let refusal = "\(taken.label) \(id) already exists on node '\(RecordedServer.node)'"
        throw .rejected(kind == .container ? refusal : "unable to \(verb) VM \(id) - \(refusal)")
    }

    /// Adds a machine that is still being made, with the disks it has already.
    /// - Returns: what takes it back.
    mutating func add(_ machine: MachineCopy, on storages: StorageCopies) -> @Sendable (inout ServerCopy) -> Void {
        let made = storages.disks(of: machine.id).map(\.id).filter { self.storages[$0] == nil }
        (machines[machine.id], self.storages) = (machine, storages)
        return { server in
            server.machines[machine.id] = nil
            for volume in made { server.storages[volume] = nil }
        }
    }

    var snapshot: ClusterSnapshot {
        let listed = machines.values.map(\.listed).sorted { $0.id < $1.id }
        let host = RecordedServer.host
        return ClusterSnapshot(
            nodes: [Node(id: RecordedServer.node, state: .online(.init(
                processor: listed.reduce(host.ownThreads) { $0 + ($1.load?.processor ?? 0) * $1.limits.cores } / Double(host.threads), cores: host.threads,
                memory: Usage(used: listed.reduce(host.ownMemory) { $0 + ($1.load?.memoryOnHost ?? 0) }, total: host.memory),
                systemDisk: Usage(used: host.systemDisk.used + storages.growth(of: "local"), total: host.systemDisk.total), uptime: host.uptime
            )))],
            machines: listed, storages: storages.all
        )
    }
}

nonisolated extension MachineCopy {
    /// As Proxmox lists it.
    fileprivate var listed: Machine {
        let current = current
        // Of one that is still being made, it only knows the number.
        if current.options.isEmpty {
            return Machine(
                id: id, node: RecordedServer.node, kind: kind, name: "\(label) \(id)", state: .unknown, limits: .init(cores: 0, memory: 0, disk: 0), tags: [], lock: lock
            )
        }
        let name = current[.name(of: kind)]
        return Machine(
            id: id, node: RecordedServer.node, kind: kind, name: name.isEmpty ? kind == .container ? "CT\(id)" : "VM \(id)" : name, state: state,
            limits: .init(cores: cores, memory: current[.memory], disk: diskSize), tags: current[.tags], lock: lock
        )
    }

    private var state: Machine.State {
        guard let run, let load = run.load else { return isTemplate ? .template : .stopped }
        return if case .paused = run.state { .paused(load) } else { .running(load) }
    }

    private var cores: Double {
        switch kind {
        case .container: current[.cores].map(Double.init) ?? current[.processorLimit] ?? Double(RecordedServer.host.threads)
        case .virtualMachine: Double(current[.pluggedProcessors] ?? current[.sockets] * (current[.cores] ?? 1))
        }
    }

    /// Of the disk it starts from, or of the file system on it, a little smaller, when that was measured.
    private var diskSize: Int64 {
        if case .measured(_, let fileSystem?) = run?.figures { return fileSystem }
        let system = kind == .container ? ["rootfs"] : current[.bootDevices]
        return system.lazy.compactMap { [current] in current.disk($0) }.first { $0.use == .data }?.size ?? 0
    }
}

nonisolated extension MachineCopy.Run {
    /// `nil` when it is asleep.
    fileprivate var load: Machine.Load? {
        switch (state, figures) {
        case (.asleep, _): nil
        case (.going, .measured(let load, _)): load
        // It holds its memory and does nothing.
        case (.paused, .measured(let load, _)):
            .init(processor: 0, memory: load.memory, memoryOnHost: load.memoryOnHost, disk: load.disk, uptime: load.uptime, received: load.received, sent: load.sent)
        case (_, .unknown(let start)):
            .init(processor: 0, memory: 0, memoryOnHost: 0, disk: nil, uptime: .seconds(Int(Date.now.timeIntervalSince(start))), received: 0, sent: 0)
        }
    }
}
