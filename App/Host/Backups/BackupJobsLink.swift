import Foundation
import ProxmoxKit

/// The backups that are made without being asked for.
nonisolated protocol BackupJobsLink: Sendable {
    func backupJobs() async throws(ProxmoxError) -> [BackupJob]
    func add(_ job: BackupJob) async throws(ProxmoxError)
    func change(_ job: BackupJob, to new: BackupJob) async throws(ProxmoxError)
    func remove(_ job: BackupJob) async throws(ProxmoxError)
    /// `nil` when it has nothing to take on that host.
    func run(_ job: BackupJob, on node: Node.ID) async throws(ProxmoxError) -> TaskID?
    /// When a schedule comes round. Throws what is wrong with it.
    func dates(of schedule: String, count: Int) async throws(ProxmoxError) -> [Date]
    func resourcePools() async throws(ProxmoxError) -> [ResourcePool]
}

nonisolated extension ProxmoxClient: BackupJobsLink {}
