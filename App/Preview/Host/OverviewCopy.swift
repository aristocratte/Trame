import Foundation
import ProxmoxKit

/// How the host of the copy does as a whole. Turned off, it only says what the real one would do.
actor OverviewCopy: HostOverviewLink {
    private unowned let link: RecordedLink
    private var notes = ""

    init(beside link: RecordedLink) { self.link = link }

    func history(of node: Node.ID, over span: HistorySpan) throws(ProxmoxError) -> [UsageSample] {
        guard span == .hour else { throw .rejected("Ce relevé ne contient que la dernière heure.") }
        return try Self.hour()
    }

    /// Nobody read the figures of the host itself: these are those of its machines, and a little for its own work.
    private static func hour() throws(ProxmoxError) -> [UsageSample] {
        let host = RecordedServer.host
        var moments: [Date: UsageSample] = [:]
        for machine in RecordedServer.machines {
            let configuration = machine.configuration
            let threads = Double(configuration[.sockets] * (configuration[.cores] ?? 1))
            for sample in try RecordedServer.history(of: machine.id) {
                let before = moments[sample.date]
                moments[sample.date] = UsageSample(
                    date: sample.date, processor: (before?.processor ?? host.ownThreads / Double(host.threads)) + sample.processor * threads / Double(host.threads),
                    memory: Usage(used: (before?.memory.used ?? host.ownMemory) + sample.memory.used, total: host.memory),
                    received: (before?.received ?? 0) + sample.received, sent: (before?.sent ?? 0) + sample.sent, read: 0, written: 0
                )
            }
        }
        return moments.values.sorted { $0.date < $1.date }
    }

    func machinesWithoutBackupJob() async throws(ProxmoxError) -> Set<Machine.ID> {
        let jobs = try await link.parts.backupJobs.backupJobs().filter(\.isOn)
        return Set(await link.snapshot().machines.filter { machine in !jobs.contains { $0.takes(machine) } }.map(\.id))
    }

    func notes(of node: Node.ID) -> HostNotes { HostNotes(text: notes) }
    func write(notes: String, of node: Node.ID, over known: HostNotes) { self.notes = notes }

    func start(_ machines: [Machine.ID], on node: Node.ID) async throws(ProxmoxError) -> TaskID { try await each(machines, .start, "startall") }
    func shutDown(_ machines: [Machine.ID], on node: Node.ID, cuttingPower: Bool) async throws(ProxmoxError) -> TaskID { try await each(machines, .shutdown, "stopall") }

    /// One task that starts the others, as Proxmox does.
    private func each(_ machines: [Machine.ID], _ action: PowerAction, _ kind: String) async throws(ProxmoxError) -> TaskID {
        let concerned = await link.snapshot().machines.filter { machines.contains($0.id) }
        let link = link
        let verb = action == .start ? "Starting" : "Stopping"
        return try await link.book.start(kind, about: "", lasting: 1, writing: concerned.map { "\(verb) \($0.kind == .container ? "CT" : "VM") \($0.id)" }) { () async throws(ProxmoxError) in
            for machine in concerned { _ = try await link.launch(.power(action), on: machine) }
        }
    }

    func restart(_ node: Node.ID) throws(ProxmoxError) { throw .rejected("Cette copie ne redémarre pas. Le vrai serveur le ferait.") }
    func shutDown(_ node: Node.ID) throws(ProxmoxError) { throw .rejected("Cette copie ne s’éteint pas. Le vrai serveur le ferait.") }
    func wake(_ node: Node.ID) throws(ProxmoxError) { throw .rejected("no wake on LAN MAC address defined for '\(node)'!") }
}
