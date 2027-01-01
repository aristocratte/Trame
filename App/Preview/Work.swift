import ProxmoxKit

/// A job under way: what Proxmox writes about it, and what is different once it is over.
nonisolated struct Work: Sendable {
    /// `qmstart`
    let kind: String
    /// Usually the number of a machine.
    let subject: String
    var seconds = 1.0
    var log: [String] = []
    /// The machines nothing else can be done to meanwhile.
    var holds: [Machine.ID: MachineCopy.Hold] = [:]
    /// What comes before the reason when it fails: `download failed: `
    var failurePrefix = ""
    /// Throws what makes the job fail: nothing has changed then.
    var finish: @Sendable (inout ServerCopy) throws(ProxmoxError) -> Void = { _ in }
    /// Takes back what was there from the start, when the job fails or is interrupted.
    var undo: @Sendable (inout ServerCopy) -> Void = { _ in }
    /// Another job, which starts as soon as this one has ended well.
    var next: (@Sendable (ServerCopy) throws(ProxmoxError) -> Work)?
}

nonisolated extension Work {
    /// A job on one machine alone.
    init(
        _ kind: String, on machine: MachineCopy, seconds: Double = 1, lock: String? = nil, log: [String] = [],
        finish: @escaping @Sendable (inout MachineCopy, inout StorageCopies) throws(ProxmoxError) -> Void
    ) {
        let id = machine.id
        self.init(kind: kind, subject: String(id), seconds: seconds, log: log, holds: [id: lock.map { .lock($0) } ?? .file]) { (server) throws(ProxmoxError) in
            guard var machine = server.machines[id] else { return }
            try finish(&machine, &server.storages)
            server.machines[id] = machine
        }
    }

    /// Long enough to see how far it is, and longer for a large disk: from two to five.
    static func seconds(toCopy size: Int64) -> Double { 2 + min(3, Double(size) / Double(30 << 30)) }

    /// A job Proxmox starts, and that finds out it cannot be done.
    static func failing(_ kind: String, on machine: MachineCopy, because reason: String, log: [String] = []) -> Work {
        Work(kind, on: machine, log: log) { (_, _) throws(ProxmoxError) in throw .rejected(reason) }
    }
}

nonisolated extension ServerCopy {
    /// Starts a job, or says why Proxmox would not.
    mutating func begin(_ job: MachineJob, on target: Machine) throws(ProxmoxError) -> Work {
        // A machine that is gone can come back, and nothing else.
        if machines[target.id] == nil, case .restoreBackup(let backup, to: .newMachine(let id, let keepsAddresses)) = job {
            return try restore(backup, beside: .forgotten(target), as: id, keepsAddresses: keepsAddresses)
        }
        let machine = try machine(target.id, target.kind)
        if job.busyMachine(on: machine.id) == machine.id, !machine.isAsleep(butCan: job) { try machine.checkIsFree() }
        return switch job {
        case .power(let action): try power(action, of: machine)
        case .shutDown(let terms): try shutDown(machine, on: terms)
        case .takeSnapshot(let name, let notes, let keepsMemory): try takeSnapshot(name, notes: notes, keepsMemory: keepsMemory, of: machine)
        case .restoreSnapshot(let name): restoreSnapshot(name, of: machine)
        case .deleteSnapshot(let name): deleteSnapshot(name, of: machine)
        case .backUp(let options): try backUp(machine, options)
        case .restoreBackup(let backup, to: .sameMachine): try restore(backup, onto: machine)
        case .restoreBackup(let backup, to: .newMachine(let id, let keepsAddresses)): try restore(backup, beside: machine, as: id, keepsAddresses: keepsAddresses)
        case .restoreChanged(let backup, let target, let changes): try restore(backup, to: target, from: machine, with: changes)
        case .growDisk(let slot, let size): try grow(slot, of: machine, to: size)
        case .moveDisk(let slot, let storage, let deletesOriginal): try move(slot, of: machine, to: storage, deletesOriginal: deletesOriginal)
        case .convertDisk(let slot, let format, let storage, let deletesOriginal):
            try convert(slot, of: machine, to: format, on: storage, deletesOriginal: deletesOriginal)
        case .giveDisk(let slot, let receiver, let newSlot): try give(slot, of: machine, to: receiver, as: newSlot)
        case .clone(let options): try clone(machine, options)
        case .convertToTemplate: try convertToTemplate(machine)
        // There is one host, and the machine is already there.
        case .migrate(let node, _, _): throw node == RecordedServer.node ? .invalid("target", "target is local node.") : .rejected("no such cluster node '\(node)'")
        case .delete(let forgets, let destroysUnlistedDisks): try delete(machine, forgets: forgets, destroysUnlistedDisks: destroysUnlistedDisks)
        }
    }
}

nonisolated extension MachineCopy {
    /// Asleep, a machine is locked for everything but going on, and disappearing.
    fileprivate func isAsleep(butCan job: MachineJob) -> Bool {
        guard isAsleep, hold == nil else { return false }
        return switch job {
        case .power(.start), .power(.resume), .delete: true
        default: false
        }
    }

    /// The jobs of a container are called `vzstart`, `vzstop`…, those of a virtual machine `qmstart`, `qmstop`…
    var taskPrefix: String { kind == .container ? "vz" : "qm" }
}

nonisolated extension Configuration {
    /// The disks with a volume of their own, but for the drives and those that are unplugged.
    var volumes: [Disk] {
        disks.filter { $0.storage != nil && $0.use != .media && $0.use != .unused }
    }
}
