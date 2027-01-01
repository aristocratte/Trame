import Foundation
import Observation
import ProxmoxKit
import SwiftUI

/// One connected server, kept up to date while the app runs.
@Observable
final class ServerSession: Identifiable {
    /// Stays the same when the server is renamed.
    let id: String
    var name: String
    let link: any ServerLink
    /// The way to root, for what Proxmox refuses to the token of the app. It is asked for by the link itself.
    let rootGate: RootGate
    let workshop = Workshop()
    let uploads = Uploads()

    /// What it said last.
    private(set) var listed: ClusterSnapshot?
    /// What it will say in a few seconds.
    private var fresh: [Machine.ID: FreshMachine] = [:]
    private(set) var tasks: [TaskRecord] = []
    private(set) var failure: ProxmoxError?
    private(set) var nodeDetails: [Node.ID: NodeDetails] = [:]
    private(set) var addresses: [Machine.ID: [String]] = [:]
    /// Bridges, processor models, devices: what each node has to offer to a machine.
    private(set) var offers: [Node.ID: HostOffer] = [:]

    /// A machine does one thing at a time.
    private(set) var jobs: [Machine.ID: Job] = [:]
    /// How many jobs have ended on a machine: what was read about it before is out of date.
    private(set) var endedJobs: [Machine.ID: Int] = [:]
    private(set) var deletions: [Volume.ID: Deletion] = [:]
    /// Storages that have just come: Proxmox takes ten seconds to measure them.
    private var newcomers: [Storage.ID: ContinuousClock.Instant] = [:]

    /// Something asked for from here. It leaves when it ends well, and stays to be read when it fails.
    struct Job: Identifiable {
        let id = UUID()
        let action: MachineJob
        var failure: String?

        var isRunning: Bool { failure == nil }
    }

    enum Deletion: Hashable {
        case running
        case failed(String)
    }

    init(id: String? = nil, name: String, link: any ServerLink, rootGate: RootGate = RootGate()) {
        self.rootGate = rootGate
        (self.id, self.name, self.link) = (id ?? name, name, link)
    }

    /// The server as it is, with the machines that are being made from here.
    var snapshot: ClusterSnapshot? { listed?.knowing(fresh.values.map(\.machine) + workshop.makings.map(\.machine)) }

    /// Runs until the surrounding task is cancelled.
    func follow() async {
        async let state: Void = followState()
        async let facts: Void = followFacts()
        _ = await (state, facts)
    }

    private func followState() async {
        while !Task.isCancelled {
            await refresh()
            try? await Task.sleep(for: .seconds(3), tolerance: .seconds(1))
        }
    }

    /// Apart from the state: a machine that does not answer about its addresses can take seconds to say so.
    private func followFacts() async {
        var described: Set<Machine.ID>?
        var deadline = ContinuousClock.now
        while !Task.isCancelled {
            if let running = listed?.runningMachines, running != described || deadline < .now {
                await readFacts()
                described = running
                deadline = .now + .seconds(60)
            }
            try? await Task.sleep(for: .seconds(1), tolerance: .milliseconds(300))
        }
    }

    private func readFacts() async {
        guard let listed else { return }
        for node in listed.nodes where node.isOnline {
            if let details = try? await link.details(of: node.id) { nodeDetails[node.id] = details }
            if let offer = try? await link.offer(of: node.id) { offers[node.id] = offer }
        }
        await withTaskGroup { group in
            for machine in listed.machines {
                group.addTask { [link] in (machine.id, try? await link.addresses(of: machine)) }
            }
            for await (machine, found) in group {
                if let found { addresses[machine] = found }
            }
        }
    }

    func refresh() async {
        let moment = Date.now
        do {
            let listed = await describing(try await link.snapshot().recalling(self.listed))
            let tasks = try await link.recentTasks()
            if let old = self.listed {
                for storage in listed.storages where !old.storages.contains(where: { $0.id == storage.id }) { newcomers[storage.id] = .now }
            }
            newcomers = newcomers.filter { $0.value.duration(to: .now) < .seconds(20) }
            (self.listed, self.tasks, failure) = (listed, tasks, nil)
            fresh = fresh.filter { id, fresh in listed.machine(id).map(fresh.isAhead) ?? false }
            workshop.makeWay(for: listed, askedAt: moment, beside: snapshot?.machines ?? [])
        } catch .cancelled {
            return
        } catch {
            failure = error
        }
    }

    /// Asks the machines that are listed by their number alone who they are.
    private func describing(_ snapshot: ClusterSnapshot) async -> ClusterSnapshot {
        let awake = Set(snapshot.nodes.filter(\.isOnline).map(\.id))
        let strangers = snapshot.machines.filter { $0.isUndescribed && awake.contains($0.node) }
        if strangers.isEmpty { return snapshot }
        let known = await withTaskGroup(of: Machine?.self) { group in
            for stranger in strangers {
                group.addTask { [link, name = jobs[stranger.id]?.action.givenName] in
                    (try? await link.setup(of: stranger)).flatMap { stranger.described(by: $0.current) } ?? name.map(stranger.named)
                }
            }
            var known: [Machine] = []
            for await machine in group { if let machine { known.append(machine) } }
            return known
        }
        return snapshot.knowing(known)
    }

    /// Returns once the server answers.
    func answer() async {
        await refresh()
        for await failure in Observations({ self.failure }) where failure == nil { return }
    }

    /// Returns once a task has ended well, and throws why it has not. The server goes on without us: one that does not answer for a while says nothing about it.
    func end(of task: TaskID) async throws(ProxmoxError) {
        while true {
            do throws(ProxmoxError) {
                guard let told = try await link.outcome(of: task).failure else { return }
                throw .rejected(TaskFailure.reason(told, in: (try? await link.log(of: task)) ?? []))
            } catch .unreachable {
                await answer()
                if Task.isCancelled { throw .cancelled }
            }
        }
    }

    /// Follows a job to its end. Only cutting the power may interrupt another one.
    ///
    /// - Parameter started: runs once Proxmox has taken it, with the task that does it.
    func launch(_ action: MachineJob, on machine: Machine, started: (TaskID) -> Void = { _ in }) async {
        await follow(action, on: machine, started: started) { [link] () async throws(ProxmoxError) in try await link.launch(action, on: machine) }
    }

    /// Takes in a machine that has just been made, until the server lists it as it is.
    ///
    /// - Parameter making: what has made it, when Proxmox starts it by itself right after.
    func welcome(_ machine: Machine, startedAfter making: TaskID?) async {
        fresh[machine.id] = FreshMachine(machine)
        guard let making else { return await refresh() }
        await follow(.power(.start), on: machine) { [link] () async throws(ProxmoxError) in try await link.start(of: machine, after: making) }
    }

    /// - Parameter begin: gives the task that does it.
    private func follow(
        _ action: MachineJob, on machine: Machine, started: (TaskID) -> Void = { _ in }, begin: () async throws(ProxmoxError) -> TaskID
    ) async {
        let busy = action.busyMachine(on: machine.id)
        if jobs[busy]?.isRunning == true, action != .power(.stop) { return }
        var job = Job(action: action)
        jobs[busy] = job

        var isTaken = false
        do {
            let task = try await begin()
            isTaken = true
            await refresh()
            started(task)
            if let told = try await link.outcome(of: task).failure {
                job.failure = TaskFailure.reason(told, in: (try? await link.log(of: task)) ?? [])
            }
        } catch {
            job.failure = error.explanation
        }
        await refresh()

        endedJobs[busy, default: 0] += 1
        // Interrupted: the machine already shows the job that took over.
        guard jobs[busy]?.id == job.id else { return }
        if job.failure == nil { note(action, on: busy) }
        jobs[busy] = nil
        // A machine that was refused, or that could not be made, is not there to say why: the one it comes from does.
        if job.failure != nil { jobs[isTaken && snapshot?.machine(busy) != nil ? busy : machine.id] = job }
    }

    /// A machine that has just been turned on or off is only listed so a few seconds later.
    private func note(_ action: MachineJob, on id: Machine.ID) {
        guard let isOn = action.leavesOn, let machine = snapshot?.machine(id), (machine.load != nil) != isOn else { return }
        fresh[id] = FreshMachine(machine.turned(on: isOn))
    }

    func dismissFailure(of machine: Machine.ID) {
        if jobs[machine]?.isRunning == false { jobs[machine] = nil }
    }

    /// Whether the volume is gone.
    func delete(_ volume: Volume, from storage: Storage) async -> Bool {
        guard deletions[volume.id] != .running else { return false }
        deletions[volume.id] = .running
        do {
            let task = try await link.delete(volume.id, from: storage)
            await refresh()
            let outcome = try await link.outcome(of: task)
            await refresh()
            deletions[volume.id] = outcome.failure.map(Deletion.failed)
        } catch {
            deletions[volume.id] = .failed(error.explanation)
        }
        return deletions[volume.id] == nil
    }

    /// Why a storage has no size.
    func silence(of storage: Storage) -> (text: String, color: Color) {
        snapshot?.isStarting(storage.node) == true || newcomers[storage.id] != nil ? ("En attente", Theme.accent) : ("Absent", Theme.danger)
    }

    /// Where backups can go for a machine.
    func backupStorages(for machine: Machine) -> [Storage] {
        snapshot?.storages(within: machine, for: .backup) ?? []
    }
}

extension MachineJob {
    /// Whether the machine is on once it has ended well. `nil` when it is as it was.
    fileprivate var leavesOn: Bool? { turnsOn ? true : turnsOff ? false : nil }

    /// What the machine it makes will be called.
    fileprivate var givenName: String? { if case .restoreChanged(_, to: .newMachine, let changes) = self { changes.name } else { nil } }
}

private nonisolated extension ServerLink {
    /// The task in which Proxmox starts a machine it has just made. It does not say which.
    func start(of machine: Machine, after making: TaskID) async throws(ProxmoxError) -> TaskID {
        for _ in 0..<20 {
            let tasks = try await tasks(of: machine)
            if let made = tasks.first(where: { $0.id == making }),
               let start = tasks.first(where: { $0.kind.hasSuffix("start") && $0.startedAt >= made.startedAt }) { return start.id }
            do { try await Task.sleep(for: .milliseconds(300)) } catch { throw .cancelled }
        }
        // It may have been turned down before it began: the task that made the machine then says why.
        let told = try await log(of: making).drop { $0 != "Execute autostart" }.dropFirst().filter { $0 != "TASK OK" }.joined(separator: "\n")
        throw .rejected(told.isEmpty ? "Proxmox ne l’a pas démarrée." : told)
    }
}

extension ClusterSnapshot {
    fileprivate var runningMachines: Set<Machine.ID> {
        Set(machines.lazy.filter { $0.load != nil }.map(\.id))
    }
}

nonisolated extension Node {
    var isOnline: Bool {
        if case .online = state { true } else { false }
    }
}
