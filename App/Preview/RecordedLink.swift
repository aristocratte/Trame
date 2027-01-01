import Foundation
import ProxmoxKit
import Synchronization

/// Stands in for `aris`, so that the whole interface can be tried before it is connected.
///
/// Reading gives what the server answered on 27 December 2026. Actions only change this copy, as Proxmox would: nothing reaches the server.
actor RecordedLink: ServerLink {
    nonisolated let recordedAt: Date? = RecordedServer.date

    var server: ServerCopy
    /// Everything that takes time, whichever part of the copy does it.
    let book: TaskBook
    /// Made once: what has been done on a part is still there when it is read again.
    nonisolated let made = Mutex<ServerParts?>(nil)
    /// How its storages are set up. One that is switched off is only there.
    var setups = RecordedServer.storageSetups
    var asleep: [StorageDefinition.ID: Storage] = [:]

    /// - Parameters:
    ///   - pace: jobs last from one to eight seconds, times this.
    ///   - storages: some the server does not have, to try what takes several of them.
    init(pace: Double = 1, with storages: [Storage] = []) {
        server = RecordedServer.copy(with: storages)
        book = TaskBook(pace: pace)
    }

    // The server

    func snapshot() -> ClusterSnapshot { server.snapshot }
    func details(of node: Node.ID) -> NodeDetails { RecordedServer.details }
    func nextMachineID() -> Machine.ID { server.nextMachineID }

    func offer(of node: Node.ID) -> HostOffer {
        HostOffer(
            bridges: RecordedServer.bridges, processorModels: ProxmoxCatalog.processorModels, chipsets: ProxmoxCatalog.chipsets,
            // They were not read.
            pciDevices: [], usbDevices: [], sharedFolders: []
        )
    }

    // Making a machine

    func create(_ order: MachineOrder) async throws(ProxmoxError) -> TaskID { try await start(server.create(order)) }
    func containerTemplates(for node: Node.ID) -> [ContainerTemplate] { TemplateCatalog.templates }
    func remoteFile(at address: URL, seenFrom node: Node.ID) throws(ProxmoxError) -> RemoteFile { try InstallerShelf.file(at: address) }
    func fetch(_ download: SystemDownload, to storage: Storage) async throws(ProxmoxError) -> TaskID { try await start(server.fetch(download, to: storage.name)) }

    // A machine

    func setup(of machine: Machine) throws(ProxmoxError) -> MachineSetup {
        let copy = try server.machine(machine.id, machine.kind)
        // Read anew: what an option was before the last change is forgotten.
        return MachineSetup(current: Configuration(copy.current.options), next: Configuration(copy.configuration.options), digest: copy.digest)
    }

    func apply(_ change: ConfigurationChange, to machine: Machine, digest: String) async throws(ProxmoxError) -> TaskID? {
        guard !change.isEmpty else { return nil }
        var copy = try server.machine(machine.id, machine.kind)
        if copy.digest != digest {
            throw .rejected(machine.kind == .container
                ? "detected modified configuration - file changed by other user? Try again."
                : "checksum mismatch (file change by other user?)")
        }
        try copy.checkIsFree()
        // Tried first: whatever is wrong with it is said at once, and nothing has changed.
        var storages = server.storages
        try copy.write(change, on: &storages)

        guard machine.kind == .virtualMachine else {
            (server.machines[machine.id], server.storages) = (copy, storages)
            return nil
        }
        let made = copy.configuration.disks.filter { storages[$0.volume] != nil && server.storages[$0.volume] == nil }
        let log = change.log(of: machine.id) + made.flatMap { disk in
            [WorkLog.created(disk.volumeName), "\(disk.id): successfully created disk '\(copy.configuration[disk.id] ?? "")'"]
        }
        let work = Work("qmconfig", on: copy, seconds: 1.5, log: log) { (machine, storages) throws(ProxmoxError) in try machine.write(change, on: &storages) }
        // Making a disk takes a moment. The rest is over before Proxmox has answered, and only leaves a trace among the tasks.
        guard made.isEmpty else { return try await start(work) }
        (server.machines[machine.id], server.storages) = (copy, storages)
        _ = try await book.outcome(of: book.start(work.kind, about: work.subject, lasting: 0, writing: work.log) {})
        return nil
    }

    func regenerateCloudInit(of machine: Machine) throws(ProxmoxError) {
        try server.machine(machine.id, machine.kind).checkIsFree()
    }

    func addresses(of machine: Machine) throws(ProxmoxError) -> [String] {
        let copy = try server.machine(machine.id, machine.kind)
        guard copy.isOn else { return [] }
        return copy.current.networkCards(in: copy.kind).compactMap { card in
            // Only a container is given its address by Proxmox. The rest is up to the network, which knows a card by its hardware address.
            if copy.kind == .container, let address = card.assignedAddress, address != "dhcp" { return String(address.prefix { $0 != "/" }) }
            return card.hardwareAddress.flatMap { RecordedServer.leases[$0] }
        }
    }

    func history(of machine: Machine, over span: HistorySpan) throws(ProxmoxError) -> [UsageSample] {
        guard span == .hour else { throw .rejected("Ce relevé ne contient que la dernière heure.") }
        return try server.machine(machine.id, machine.kind).wasMeasured ? RecordedServer.history(of: machine.id) : []
    }

    func snapshots(of machine: Machine) throws(ProxmoxError) -> [Snapshot] {
        try server.machine(machine.id, machine.kind).snapshots.map(\.snapshot)
    }

    func write(notes: String, on snapshot: Snapshot.ID, of machine: Machine) throws(ProxmoxError) {
        var copy = try server.machine(machine.id, machine.kind)
        guard let index = copy.snapshots.firstIndex(where: { $0.snapshot.id == snapshot }) else { throw .rejected("snapshot '\(snapshot)' does not exist") }
        copy.snapshots[index].change(notes: notes)
        server.machines[machine.id] = copy
    }

    // A storage

    func volumes(on storage: Storage) -> [Volume] {
        server.storages.volumes(on: storage.name).map(\.listed).sorted { ($0.createdAt ?? .distantPast, $0.id) > ($1.createdAt ?? .distantPast, $1.id) }
    }

    func notes(on volume: Volume.ID, of storage: Storage) throws(ProxmoxError) -> String {
        try backup(volume).notes ?? ""
    }

    func write(notes: String, on volume: Volume.ID, of storage: Storage) throws(ProxmoxError) {
        var backup = try backup(volume)
        backup.notes = notes.isEmpty ? nil : notes
        server.storages[volume] = backup
    }

    func protect(_ volume: Volume.ID, _ isProtected: Bool, on storage: Storage) throws(ProxmoxError) {
        var backup = try backup(volume)
        backup.isProtected = isProtected
        server.storages[volume] = backup
    }

    private func backup(_ id: Volume.ID) throws(ProxmoxError) -> VolumeCopy {
        guard let volume = server.storages[id] else { throw .rejected("volume '\(id)' does not exist") }
        guard volume.kind == .backup else { throw .rejected("only backups can have notes") }
        return volume
    }

    func configuration(in backup: Volume.ID, on node: Node.ID) throws(ProxmoxError) -> String {
        try server.configurationFile(in: backup)
    }

    func delete(_ volume: Volume.ID, from storage: Storage) async throws(ProxmoxError) -> TaskID {
        try await start(server.deleteVolume(volume))
    }

    // The firewall and the rights. The server was never asked about them: a machine starts without any.

    func firewall(of machine: Machine) throws(ProxmoxError) -> Firewall { try server.machine(machine.id, machine.kind).firewall.listed }

    func firewallMacros() -> [FirewallMacro] { ProxmoxCatalog.macros }

    func grants(on machine: Machine) throws(ProxmoxError) -> [AccessGrant] { try server.machine(machine.id, machine.kind).grants }

    func give(_ role: String, to holder: AccessHolder, on machine: Machine) async throws(ProxmoxError) {
        let directory = try await accessDirectory()
        var copy = try server.machine(machine.id, machine.kind)
        if !directory.roles.contains(where: { $0.name == role }) { throw .rejected("role '\(role)' does not exist") }
        if !directory.holders.contains(holder) {
            throw switch holder {
            case .user(let name): .rejected("user '\(name)' does not exist")
            case .group(let name): .rejected("group '\(name)' does not exist")
            case .token(let name): .rejected("no such token '\(name.split(separator: "!").last ?? "")' for user '\(name.split(separator: "!").first ?? "")'")
            }
        }
        // It can do everything as it is: Proxmox says yes, and writes nothing.
        if holder == .user("root@pam") { return }
        copy.grants = copy.grants.applying(.give(role, holder), on: machine)
        server.machines[machine.id] = copy
    }

    func revoke(_ grant: AccessGrant) {
        for id in server.machines.keys { server.machines[id]?.grants.removeAll { $0 == grant } }
    }

    func accessDirectory() async throws(ProxmoxError) -> AccessDirectory { AccessDirectory(try await parts.accounts.accounts()) }

    // Nobody answers behind a copy.

    func terminal(of machine: Machine) throws(ProxmoxError) -> any TerminalLine { throw .rejected("Cette copie ne parle pas à la machine.") }
    func screen(of machine: Machine) throws(ProxmoxError) -> any ScreenLine { throw .rejected("Cette copie ne parle pas à la machine.") }

    // Tasks

    func tasks(of machine: Machine) async -> [TaskRecord] { await book.records.filter { $0.subject == String(machine.id) } }
    /// Proxmox only gives the last ones.
    func recentTasks() async -> [TaskRecord] { Array(await book.records.prefix(25)) }
    func log(of task: TaskID) async throws(ProxmoxError) -> [String] { try await book.log(of: task) }
    func outcome(of task: TaskID) async throws(ProxmoxError) -> TaskOutcome { try await book.outcome(of: task) }
    func interrupt(_ task: TaskID) async throws(ProxmoxError) { try await book.interrupt(task) }

    func launch(_ job: MachineJob, on machine: Machine) async throws(ProxmoxError) -> TaskID {
        // Cutting the power does not wait for a shutdown that hangs.
        let overruled = job == .power(.stop) ? await endShutdown(of: machine) : nil
        var work = try server.begin(job, on: machine)
        if let overruled { work.log = ["overruled \(overruled.kind) tasks: \(overruled.id.rawValue)"] + work.log }
        return try await start(work)
    }

    /// The shutdown under way that had to be ended.
    private func endShutdown(of machine: Machine) async -> TaskRecord? {
        guard let shutdown = await tasks(of: machine).first(where: { $0.state == .running && $0.kind.hasSuffix("shutdown") }) else { return nil }
        try? await interrupt(shutdown.id)
        return shutdown
    }

    /// Its machines are held before anybody else is heard, and until it is over.
    private func start(_ work: Work) async throws(ProxmoxError) -> TaskID {
        for (machine, hold) in work.holds { server.machines[machine]?.hold = hold }
        return try await book.start(
            work.kind, about: work.subject, lasting: work.seconds, writing: work.log, failingWith: work.failurePrefix,
            finish: { () async throws(ProxmoxError) in try await self.finish(work) }, undo: { await self.undo(work) }
        )
    }

    private func finish(_ work: Work) async throws(ProxmoxError) {
        var changed = server
        do {
            for machine in work.holds.keys { changed.machines[machine]?.hold = nil }
            try work.finish(&changed)
        } catch {
            undo(work)
            throw error
        }
        server = changed
        if let next = work.next { _ = try? await start(next(server)) }
    }

    private func undo(_ work: Work) {
        for machine in work.holds.keys { server.machines[machine]?.hold = nil }
        work.undo(&server)
    }
}

private nonisolated extension ConfigurationChange {
    /// As the command it amounts to.
    func log(of machine: Machine.ID) -> [String] {
        var words = values.sorted { $0.key < $1.key }.map { "-\($0.key) \($0.key == "cipassword" ? "<hidden>" : $0.value)" }
        if !removals.isEmpty { words.append("-delete \(removals.sorted().joined(separator: ","))") }
        return "update VM \(machine): \(words.joined(separator: " "))".split(separator: "\n").map(String.init)
    }
}

private nonisolated extension VolumeCopy {
    /// Proxmox only gives the first line of the notes in a list.
    var listed: Volume {
        Volume(id: id, kind: kind, size: size, createdAt: createdAt, machine: machine, notes: notes?.split(separator: "\n").first.map(String.init), isProtected: isProtected)
    }
}
