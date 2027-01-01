import Foundation
import Observation
import ProxmoxKit

/// A machine that has been asked for, from that moment until it is there.
@Observable
final class Making: Identifiable {
    private(set) var recipe: any MachineRecipe
    let origin: Origin
    let escort: Escort
    private(set) var stage: Stage { didSet { since = .now } }
    /// When it came to that stage.
    private(set) var since = Date.now
    /// All the server has done for it so far, the last one maybe not over.
    private(set) var tasks: [TaskID] = []
    /// Why Proxmox would not interrupt it.
    private(set) var refusal: String?
    @ObservationIgnored var work: Task<Void, Never>?

    /// What one goes back to when it is given up.
    enum Origin {
        /// The form, with all that was in it.
        case draft(NewMachine)
        /// The machine whose backup it was to be made of.
        case machine(Machine.ID, MachineTab)
        /// The storage where the backup of a machine that is gone was found.
        case storage(Storage.ID)
    }

    enum Step: Hashable {
        case fetch, make
    }

    /// One at a time.
    enum Stage: Hashable {
        /// Without its task until Proxmox has taken it.
        case working(Step, TaskID?)
        /// Somebody has had enough of it, and the server cleans up.
        case stopping
        case failed(Failure)
        /// Somebody else has taken that number in the meantime. It has moved to the next one, and waits to be told to go on.
        case numberTaken(Machine.ID, by: String)
    }

    struct Failure: Hashable {
        /// In Proxmox's words.
        let reason: String
        /// Whether the same may go through another time: a network comes back, a storage gets some room. What is written wrong stays wrong.
        let mayPass: Bool

        init(_ error: ProxmoxError) {
            reason = error.explanation
            mayPass = if case .rejected(let message) = error { !message.hasPrefix("Parameter verification failed") } else { true }
        }
    }

    init(_ recipe: any MachineRecipe, from origin: Origin, escort: Escort) {
        (self.recipe, self.origin, self.escort) = (recipe, origin, escort)
        stage = .working(.make, nil)
    }

    var number: Machine.ID { recipe.machine.id }

    /// As the lists show it meanwhile.
    var machine: Machine { recipe.machine.held(by: isWorking ? "create" : nil) }

    var isWorking: Bool {
        switch stage {
        case .working, .stopping: true
        case .failed, .numberTaken: false
        }
    }

    /// Whether nothing of it is on the server, so that its number can be somebody else's.
    var isOnlyPlanned: Bool {
        switch stage {
        case .working(.fetch, _), .failed, .numberTaken: true
        case .working(.make, _), .stopping: false
        }
    }

    // What there is to do

    /// Goes through what is left. `true` once the machine is there, otherwise `stage` says what stands in the way.
    func proceed(in session: ServerSession) async -> Bool {
        do throws(ProxmoxError) {
            if case .download(let download, let storage)? = recipe.system { try await fetch(download, to: storage, in: session) }
            try await make(in: session)
            return true
        } catch {
            await stumble(on: error, in: session)
            return false
        }
    }

    private func fetch(_ download: SystemDownload, to storage: Storage, in session: ServerSession) async throws(ProxmoxError) {
        stage = .working(.fetch, nil)
        guard let task = try await session.workshop.fetches.task(bringing: download, to: storage, in: session) else { return }
        // Somebody may have had enough of it while Proxmox was being asked.
        if Task.isCancelled {
            await session.workshop.letGo(of: task, in: session)
            throw .cancelled
        }
        tasks.append(task)
        stage = .working(.fetch, task)
        try await session.end(of: task)
    }

    private func make(in session: ServerSession) async throws(ProxmoxError) {
        if Task.isCancelled { throw .cancelled }
        stage = .working(.make, nil)
        let known = Set(session.tasks.map(\.id))
        let task: TaskID
        do {
            task = try await recipe.ask(session.link)
        } catch .unreachable(let reason) {
            // It may have gone through, and the answer alone been lost.
            await session.answer()
            guard let record = session.tasks.first(where: { !known.contains($0.id) && isAbout($0) }) else { throw .unreachable(reason) }
            task = record.id
        }
        tasks.append(task)
        if stage == .stopping { await end(task, over: session.link) } else { stage = .working(.make, task) }
        await session.refresh()
        try await session.end(of: task)
    }

    private func isAbout(_ record: TaskRecord) -> Bool { record.machine == number && record.kind.hasSuffix(recipe.taskKind) }

    private func stumble(on error: ProxmoxError, in session: ServerSession) async {
        guard error != .cancelled else { return }
        if stage == .working(.make, nil) {
            // Turned down at once. Proxmox has several ways to say that a number is taken, and one list of machines.
            await session.refresh()
            if stage != .stopping, let other = session.listed?.machine(number) { return makeWay(for: other, beside: session.snapshot?.machines ?? []) }
        }
        if stage != .stopping { stage = .failed(Failure(error)) }
    }

    // What can happen meanwhile

    /// Ends it on the server, which cleans up after itself: nothing is left of the machine.
    func interrupt(over link: any ServerLink) async {
        guard case .working(.make, let task) = stage else { return }
        (stage, refusal) = (.stopping, nil)
        // Without its task, it ends as soon as it has begun.
        if let task { await end(task, over: link) }
    }

    private func end(_ task: TaskID, over link: any ServerLink) async {
        do { try await link.interrupt(task) } catch {
            // It goes on.
            if stage == .stopping { (stage, refusal) = (.working(.make, task), error.explanation) }
        }
    }

    func dismissRefusal() { refusal = nil }

    /// Leaves its number to a machine that has it on the server, for the next one that is free.
    func makeWay(for other: Machine, beside machines: [Machine]) {
        work?.cancel()
        let (taken, before) = (Set(machines.map(\.id)), number)
        recipe = recipe.numbered(((before + 1)...).first { !taken.contains($0) } ?? before)
        if case .draft(let draft) = origin { draft.number = String(number) }
        stage = .numberTaken(before, by: other.name)
        escort.lead(from: before, to: .machine(number))
    }
}
