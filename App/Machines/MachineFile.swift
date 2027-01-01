import Observation
import ProxmoxKit
import SwiftUI

/// What Proxmox keeps about one machine, and what the person is changing in it.
///
/// Edits stay here until they are applied together: nothing reaches the server before that.
@Observable
final class MachineFile {
    struct Backup: Identifiable, Hashable {
        let volume: Volume
        let storage: Storage

        var id: Volume.ID { volume.id }
    }

    private(set) var setup: Reading<MachineSetup> = .pending
    private(set) var snapshots: Reading<[Snapshot]> = .pending
    /// Newest first, wherever they are.
    private(set) var backups: Reading<[Backup]> = .pending
    private(set) var tasks: Reading<[TaskRecord]> = .pending
    private(set) var isApplying = false
    /// Why the last change was turned down.
    private(set) var refusal: String?

    /// Only the options that differ from the server, `nil` for one that goes away.
    /// Kept apart from what was read, so that a change made elsewhere is not undone by ours.
    private var edits: [String: String?] = [:]

    /// Whether the machine is still to be made: nothing of it is on the server.
    let isPlan: Bool

    init() { isPlan = false }

    /// For a machine that does not exist yet.
    init(planning configuration: Configuration) {
        isPlan = true
        setup = .ready(MachineSetup(current: Configuration(), next: Configuration(), digest: ""))
        edits = configuration.options.mapValues { $0 }
    }

    /// With the edits: what the machine will be once they are applied.
    var configuration: Configuration {
        edits.reduce(into: setup.value?.next ?? Configuration()) { $0[$1.key] = $1.value }
    }

    subscript<Value>(setting: Setting<Value>) -> Value {
        get { configuration[setting] }
        set { edit { $0[setting] = newValue } }
    }

    /// An option as a whole, to add or take away a disk, a card or a device.
    subscript(option: String) -> String? {
        get { configuration[option] }
        set { edit { $0[option] = newValue } }
    }

    func binding<Value>(_ setting: Setting<Value>) -> Binding<Value> {
        Binding { self[setting] } set: { self[setting] = $0 }
    }

    /// The options changed and not applied.
    var edited: Set<String> { Set(edits.keys) }
    /// The options that a running machine will only take at its next start.
    var waiting: Set<String> { setup.value?.waiting ?? [] }

    enum Standing {
        case settled, edited, waiting
    }

    func standing(of option: String) -> Standing {
        edited.contains(option) ? .edited : waiting.contains(option) ? .waiting : .settled
    }

    /// `cpu` holds six settings: only the one that was changed says so.
    func standing(of entry: OptionEntry) -> Standing {
        let standing = standing(of: entry.option)
        guard entry.id != entry.option, let setup = setup.value else { return standing }
        if standing == .edited, !entry.isSame(configuration, setup.next) { return .edited }
        return waiting.contains(entry.option) && !entry.isSame(setup.current, setup.next) ? .waiting : .settled
    }

    private func edit(_ change: (inout Configuration) -> Void) {
        guard let base = setup.value?.next else { return }
        var configuration = configuration
        change(&configuration)
        // Nothing to compare a plan with. And a change leaves out what is settled for good once a machine is made, like `unprivileged`: here it is still open.
        if isPlan { return edits = configuration.options.mapValues { $0 } }
        let difference = ConfigurationChange(from: base, to: configuration)
        edits = Dictionary(uniqueKeysWithValues: difference.options.map { ($0, configuration[$0]) })
    }

    /// How many times everything was put back: a field that holds something it could not write forgets it then.
    private(set) var discards = 0

    func discard() {
        settle()
        discards += 1
    }

    private func settle() {
        edits = [:]
        refusal = nil
    }

    func apply(to machine: Machine, in session: ServerSession) async {
        guard !edits.isEmpty else { return }
        if await send(configuration, to: machine, in: session) { settle() }
        await load(machine, from: session)
    }

    /// Sends one setting at once, and leaves what is being prepared here as it is. `false` when it was turned down: `refusal` says why.
    @discardableResult
    func set<Value>(_ setting: Setting<Value>, to value: Value, of machine: Machine, in session: ServerSession) async -> Bool {
        guard var wanted = setup.value?.next else { return false }
        wanted[setting] = value
        let isDone = await send(wanted, to: machine, in: session)
        if isDone { edits[setting.option] = nil }
        await load(machine, from: session)
        return isDone
    }

    private func send(_ wanted: Configuration, to machine: Machine, in session: ServerSession) async -> Bool {
        guard !isApplying, let setup = setup.value else { return false }
        isApplying = true
        defer { isApplying = false }
        do {
            let task = try await session.link.apply(ConfigurationChange(from: setup.next, to: wanted), to: machine, digest: setup.digest)
            refusal = if let task { try await session.link.outcome(of: task).failure } else { nil }
        } catch {
            refusal = error.explanation
        }
        await session.refresh()
        return refusal == nil
    }

    func load(_ machine: Machine, from session: ServerSession) async {
        let link = session.link
        let storages = session.backupStorages(for: machine)
        async let setup = Self.read { () async throws(ProxmoxError) in try await link.setup(of: machine) }
        async let snapshots = Self.read { () async throws(ProxmoxError) in try await link.snapshots(of: machine) }
        async let tasks = Self.read { () async throws(ProxmoxError) in try await link.tasks(of: machine) }
        async let backups = Self.read { () async throws(ProxmoxError) in
            var found: [Backup] = []
            for storage in storages {
                found += try await link.volumes(on: storage)
                    .filter { $0.kind == .backup && $0.machine == machine.id }
                    .map { Backup(volume: $0, storage: storage) }
            }
            return found.sorted { ($0.volume.createdAt ?? .distantPast) > ($1.volume.createdAt ?? .distantPast) }
        }
        let readings = await (setup, snapshots, backups, tasks)
        guard !Task.isCancelled else { return }
        (self.setup, self.snapshots, self.backups, self.tasks) = readings
    }

    private nonisolated static func read<Value>(_ request: @Sendable () async throws(ProxmoxError) -> Value) async -> Reading<Value> {
        do { return .ready(try await request()) } catch { return .failed(error.explanation) }
    }
}
