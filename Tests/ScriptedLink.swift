import Foundation
import ProxmoxKit
@testable import Trame

/// A server with one container, whose jobs end when the test says so.
actor ScriptedLink: ServerLink {
    nonisolated let recordedAt: Date? = nil
    private(set) var launched: [MachineJob] = []
    private var refusal: ProxmoxError?
    private var outcomes: [TaskID: TaskOutcome] = [:]
    private var volumes: [Volume]
    private var configurations: [Machine.ID: Configuration]
    private(set) var applied: [ConfigurationChange] = []

    /// What it lists, when it is not its usual machines.
    private var listing: ClusterSnapshot?

    init(volumes: [Volume] = [], configurations: [Machine.ID: Configuration] = [:], listing: ClusterSnapshot? = nil) {
        self.listing = listing
        self.volumes = volumes
        self.configurations = configurations
    }

    func refuse(with error: ProxmoxError?) { refusal = error }

    func list(_ snapshot: ClusterSnapshot) { listing = snapshot }

    /// Ends the nth job launched.
    func end(_ index: Int, with outcome: TaskOutcome) throws {
        outcomes[try Self.task(index)] = outcome
    }

    /// Returns once that many jobs have been launched.
    func waitForLaunches(_ count: Int) async {
        while launched.count < count { await Task.yield() }
    }

    func snapshot() -> ClusterSnapshot {
        listing ?? ClusterSnapshot(nodes: [], machines: [.sample(id: 109), .sample(id: 110)], storages: [.sample("local"), .sample("nas")])
    }

    func launch(_ job: MachineJob, on machine: Machine) throws(ProxmoxError) -> TaskID {
        if let refusal { throw refusal }
        launched.append(job)
        return try Self.task(launched.count - 1)
    }

    func delete(_ volume: Volume.ID, from storage: Storage) throws(ProxmoxError) -> TaskID {
        if let refusal { throw refusal }
        volumes.removeAll { $0.id == volume }
        outcomes[try Self.task(99)] = .succeeded
        return try Self.task(99)
    }

    func outcome(of task: TaskID) async throws(ProxmoxError) -> TaskOutcome {
        while true {
            if let outcome = outcomes[task] { return outcome }
            await Task.yield()
        }
    }

    func volumes(on storage: Storage) -> [Volume] { volumes.filter { $0.id.hasPrefix("\(storage.name):") } }
    func snapshots(of machine: Machine) throws(ProxmoxError) -> [Snapshot] {
        if let refusal { throw refusal }
        return [Snapshot(id: "de-\(machine.id)", takenAt: .now, notes: nil, holdsMemory: false)]
    }

    func setup(of machine: Machine) throws(ProxmoxError) -> MachineSetup {
        guard let configuration = configurations[machine.id] else { throw .rejected("not scripted") }
        return MachineSetup(current: configuration, next: configuration, digest: "digest")
    }

    func apply(_ change: ConfigurationChange, to machine: Machine, digest: String) throws(ProxmoxError) -> TaskID? {
        if let refusal { throw refusal }
        applied.append(change)
        for (option, value) in change.values { configurations[machine.id]?[option] = value }
        for option in change.removals { configurations[machine.id]?[option] = nil }
        return nil
    }

    /// As somebody else would, from another window.
    func write(_ value: String?, to option: String, of machine: Machine.ID) { configurations[machine]?[option] = value }

    func details(of node: Node.ID) throws(ProxmoxError) -> NodeDetails { throw .rejected("not scripted") }
    func offer(of node: Node.ID) throws(ProxmoxError) -> HostOffer { throw .rejected("not scripted") }
    func nextMachineID() -> Machine.ID { 111 }
    func regenerateCloudInit(of machine: Machine) {}
    func addresses(of machine: Machine) -> [String] { [] }
    func history(of machine: Machine, over span: HistorySpan) -> [UsageSample] { [] }
    func write(notes: String, on snapshot: Snapshot.ID, of machine: Machine) {}
    func notes(on volume: Volume.ID, of storage: Storage) -> String { "" }
    func write(notes: String, on volume: Volume.ID, of storage: Storage) {}
    func protect(_ volume: Volume.ID, _ isProtected: Bool, on storage: Storage) {}
    func configuration(in backup: Volume.ID, on node: Node.ID) -> String { "" }
    func firewallMacros() -> [FirewallMacro] { [] }
    func grants(on machine: Machine) -> [AccessGrant] { [] }
    func give(_ role: String, to holder: AccessHolder, on machine: Machine) {}
    func revoke(_ grant: AccessGrant) {}
    func accessDirectory() -> AccessDirectory { AccessDirectory(holders: [], roles: []) }
    func tasks(of machine: Machine) -> [TaskRecord] { [] }
    func recentTasks() -> [TaskRecord] { [] }
    func log(of task: TaskID) -> [String] { [] }
    func terminal(of machine: Machine) throws(ProxmoxError) -> any TerminalLine { throw .rejected("not scripted") }
    func screen(of machine: Machine) throws(ProxmoxError) -> any ScreenLine { throw .rejected("not scripted") }

    private nonisolated static func task(_ index: Int) throws(ProxmoxError) -> TaskID {
        try TaskID(parsing: "UPID:pve:\(String(format: "%08X", index)):00000000:6B308956:vzjob:109:root@pam:")
    }
}

/// What a server of the tests answers to whatever it has not been told about.
nonisolated extension ServerLink {
    var parts: ServerParts { RecordedLink(pace: 0).parts }
    func create(_ order: MachineOrder) async throws(ProxmoxError) -> TaskID { throw .rejected("not scripted") }
    func containerTemplates(for node: Node.ID) async throws(ProxmoxError) -> [ContainerTemplate] { throw .rejected("not scripted") }
    func remoteFile(at address: URL, seenFrom node: Node.ID) async throws(ProxmoxError) -> RemoteFile { throw .rejected("not scripted") }
    func fetch(_ download: SystemDownload, to storage: Storage) async throws(ProxmoxError) -> TaskID { throw .rejected("not scripted") }
    func interrupt(_ task: TaskID) async throws(ProxmoxError) { throw .rejected("not scripted") }
}

nonisolated extension Machine {
    static func sample(id: Int, name: String = "web", load: Load? = .init(processor: 0.1, memory: 1, memoryOnHost: 1, disk: nil, uptime: .seconds(60), received: 0, sent: 0)) -> Machine {
        Machine(
            id: id, node: "pve", kind: .container, name: name, state: load.map(State.running) ?? .stopped,
            limits: Limits(cores: 2, memory: 2, disk: 2), tags: [], lock: nil
        )
    }
}

nonisolated extension Storage {
    static func sample(_ name: String) -> Storage {
        Storage(id: "pve/\(name)", name: name, node: "pve", isShared: false, usage: Usage(used: 1, total: 2), accepts: [.backup])
    }
}

nonisolated extension Volume {
    static func backup(_ id: String, of machine: Machine.ID, at seconds: Double) -> Volume {
        Volume(id: id, kind: .backup, size: 1, createdAt: Date(timeIntervalSince1970: seconds), machine: machine, notes: nil, isProtected: false)
    }
}
