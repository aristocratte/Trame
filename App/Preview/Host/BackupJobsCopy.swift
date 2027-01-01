import Foundation
import ProxmoxKit

/// The scheduled backups of the copy. The server it was made from has none.
actor BackupJobsCopy: BackupJobsLink {
    private unowned let link: RecordedLink
    private var jobs: [BackupJob] = []

    init(beside link: RecordedLink) { self.link = link }

    func backupJobs() -> [BackupJob] {
        jobs.map { job in
            var job = job
            job.nextRun = job.isOn ? CalendarEvent(job.schedule)?.next(after: .now, in: .current) : nil
            return job
        }
    }

    func add(_ job: BackupJob) throws(ProxmoxError) {
        try check(job)
        jobs.append(job)
    }

    func change(_ job: BackupJob, to new: BackupJob) throws(ProxmoxError) {
        try check(new)
        guard let index = jobs.firstIndex(where: { $0.id == job.id }) else { throw .rejected("No such job '\(job.id)'") }
        jobs[index] = new
    }

    func remove(_ job: BackupJob) { jobs.removeAll { $0.id == job.id } }

    private func check(_ job: BackupJob) throws(ProxmoxError) {
        if CalendarEvent(job.schedule) == nil { throw .invalid("schedule", "invalid format - unable to parse calendar event") }
    }

    func dates(of schedule: String, count: Int) throws(ProxmoxError) -> [Date] {
        guard let event = CalendarEvent(schedule) else { throw .invalid("schedule", "invalid format - unable to parse calendar event") }
        var dates: [Date] = []
        while dates.count < count, let next = event.next(after: dates.last ?? .now, in: .current) { dates.append(next) }
        return dates
    }

    /// One task for all of its machines, that backs them up one after the other.
    func run(_ job: BackupJob, on node: Node.ID) async throws(ProxmoxError) -> TaskID? {
        let machines = await link.snapshot().machines.filter { job.takes($0) && $0.state != .template }
        guard !machines.isEmpty, case .storage(let storage) = job.destination else { return nil }
        let link = link
        let options = BackupOptions(storage: storage, mode: job.mode, compression: job.compression, notes: job.notes, isProtected: job.isProtected)
        return try await link.book.start("vzdump", about: "", lasting: 3, writing: machines.map { "INFO: Starting Backup of VM \($0.id) (\($0.kind.rawValue))" }) { () async throws(ProxmoxError) in
            for machine in machines { _ = try await link.launch(.backUp(options), on: machine) }
        }
    }

    func resourcePools() async throws(ProxmoxError) -> [ResourcePool] { try await link.parts.accounts.resourcePools() }
}
