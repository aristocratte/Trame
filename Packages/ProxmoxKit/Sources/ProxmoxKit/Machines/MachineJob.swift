/// Something Proxmox does to a machine in the background.
public enum MachineJob: Hashable, Sendable {
    case power(PowerAction)
    /// A shutdown on other terms than the usual ones.
    case shutDown(ShutdownTerms)
    /// Keeping the memory only makes sense for a running virtual machine.
    case takeSnapshot(name: String, notes: String, keepsMemory: Bool)
    /// Puts disks and settings back as they were. Everything since then is lost.
    case restoreSnapshot(Snapshot.ID)
    case deleteSnapshot(Snapshot.ID)
    case backUp(BackupOptions)
    case restoreBackup(Volume.ID, to: RestoreTarget)
    /// The same, with something else than what the backup says.
    case restoreChanged(Volume.ID, to: RestoreTarget, RestoreChanges)
    case growDisk(Disk.ID, to: Int64)
    /// To another storage of the same node. Otherwise the old volume stays, unplugged.
    case moveDisk(Disk.ID, to: String, deletesOriginal: Bool)
    /// The same, written in another format: on another storage, or where it is. Virtual machines only.
    case convertDisk(Disk.ID, to: DiskFormat, on: String, deletesOriginal: Bool)
    /// Hands a disk over to another machine, in the slot given.
    case giveDisk(Disk.ID, to: Machine.ID, slot: Disk.ID)
    case clone(CloneOptions)
    /// For good: a template never starts again.
    case convertToTemplate
    /// A container cannot move while it runs: it is shut down, moved, and started again.
    ///
    /// `localDisks` is for those the other node cannot reach where they are, `nil` when there are none. They go to the storages it names, `["local-lvm": "data"]`,
    /// or to those of the same name.
    case migrate(to: Node.ID, whileRunning: Bool, localDisks: [String: String]?)
    /// With its disks. `forgets` also takes it out of backup jobs, replication and high availability.
    case delete(forgets: Bool, destroysUnlistedDisks: Bool)
}

public enum PowerAction: Hashable, Sendable, CaseIterable {
    case start
    /// Asks the system inside to stop.
    case shutdown
    case reboot
    /// Cuts the power, even in the middle of a shutdown that hangs.
    case stop
    /// Presses the reset button. Virtual machines only, like those below.
    case reset
    case pause
    case resume
    /// Writes the memory to a disk and turns it off. It goes on from there at the next start.
    case hibernate

    public var needsVirtualMachine: Bool {
        switch self {
        case .start, .shutdown, .reboot, .stop: false
        case .reset, .pause, .resume, .hibernate: true
        }
    }
}

extension MachineJob {
    /// The machine nothing else can be done to meanwhile: the one it is launched on, unless a backup is restored beside it.
    public func busyMachine(on machine: Machine.ID) -> Machine.ID {
        switch self {
        case .restoreBackup(_, to: .newMachine(let id, _)), .restoreChanged(_, to: .newMachine(let id, _), _): id
        default: machine
        }
    }

    /// The backup it makes a machine of, when each disk goes back where it was.
    fileprivate var backupPutBack: Volume.ID? {
        switch self {
        case .restoreBackup(let backup, _): backup
        case .restoreChanged(let backup, _, let changes): changes.storage == nil ? backup : nil
        default: nil
        }
    }
}

extension ProxmoxClient {
    /// Returns once the job has started. `outcome(of:)` waits for its end.
    public func launch(_ job: MachineJob, on machine: Machine) async throws(ProxmoxError) -> TaskID {
        var request = try job.request(on: machine)
        if machine.kind == .container, let backup = job.backupPutBack {
            try Configuration(file: await configuration(in: backup, on: machine.node)).placeVolumes(in: &request.parameters)
        }
        switch (job, machine.kind) {
        case (.power(.stop), _):
            do {
                return try await begin(request)
            } catch .rejected(let reason) where reason.contains("overrule-shutdown") {
                // Refused for a machine under high availability, which has its own way to stop it, and unknown before version 8.2.
                if reason.contains("not defined") { await endShutdown(of: machine) }
                return try await begin(JobRequest(method: request.method, path: request.path))
            }

        case (.convertToTemplate, .container):
            // Proxmox starts a task there too, and does not say which.
            try await api.call(request.method, request.path, request.parameters)
            guard let task = try await tasks(of: machine).first(where: { $0.kind == "vztemplate" }) else {
                throw .unexpectedResponse("/\(request.path.joined(separator: "/")): no task was started")
            }
            return task.id

        default:
            return try await begin(request)
        }
    }

    private func begin(_ request: JobRequest) async throws(ProxmoxError) -> TaskID {
        try TaskID(parsing: await api.call(request.method, request.path, request.parameters).decode())
    }

    /// Until it ends, a shutdown keeps everything else waiting. If it cannot be ended, the power cut will say so.
    private func endShutdown(of machine: Machine) async {
        for task in (try? await tasks(of: machine)) ?? [] where task.state == .running && task.kind.hasSuffix("shutdown") {
            try? await interrupt(task.id)
        }
    }

    /// The number Proxmox would give to the next machine.
    public func nextMachineID() async throws(ProxmoxError) -> Machine.ID {
        try await api.call(.get, ["cluster", "nextid"]).decode()
    }

    /// Writes the cloud-init drive again, so that the machine reads its new settings at the next start.
    public func regenerateCloudInit(of machine: Machine) async throws(ProxmoxError) {
        try await api.call(.put, machine.path + ["cloudinit"])
    }
}

extension Machine {
    /// `/nodes/pve/lxc/109`
    var path: [String] { ["nodes", node, kind.rawValue, String(id)] }
}
