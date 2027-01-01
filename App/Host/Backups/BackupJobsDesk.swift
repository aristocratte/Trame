import Observation
import ProxmoxKit
import SwiftUI

/// The scheduled backups of a server, and what each machine already has.
@Observable
final class BackupJobsDesk {
    struct Content: Sendable {
        var jobs: [BackupJob]
        var pools: [ResourcePool]
        /// The latest backup of each machine, wherever it is.
        var latest: [Machine.ID: Volume]
    }

    private(set) var content: Reading<Content> = .pending
    /// Why Proxmox would not do the last thing it was asked.
    var refusal: String?
    private let session: ServerSession
    private var link: any BackupJobsLink { session.link.parts.backupJobs }

    init(_ session: ServerSession) { self.session = session }

    func load() async {
        do throws(ProxmoxError) {
            async let pools = try? link.resourcePools()
            let jobs = try await link.backupJobs()
            var latest: [Machine.ID: Volume] = [:]
            for storage in session.snapshot?.storages ?? [] where storage.accepts.contains(.backup) && storage.usage != nil {
                // Newest first. A storage that does not answer hides nothing of the others.
                for volume in (try? await session.link.volumes(on: storage)) ?? [] where volume.kind == .backup {
                    guard let machine = volume.machine, (volume.createdAt ?? .distantPast) > (latest[machine]?.createdAt ?? .distantPast) else { continue }
                    latest[machine] = volume
                }
            }
            content = .ready(Content(jobs: jobs, pools: await pools ?? [], latest: latest))
        } catch .cancelled { return } catch {
            // What was read before is still worth reading.
            if content.value == nil { content = .failed(error.explanation) } else { refusal = error.explanation }
        }
    }

    /// Does one thing, then reads again.
    func ask(_ request: @escaping (any BackupJobsLink) async throws(ProxmoxError) -> Void) {
        refusal = nil
        Task {
            do throws(ProxmoxError) { try await request(link) } catch { withAnimation(Motion.state) { refusal = error.explanation } }
            await load()
            await session.refresh()
        }
    }

    /// On every host that has something for it.
    func run(_ job: BackupJob) {
        let nodes = job.node.map { [$0] } ?? session.snapshot?.nodes.filter(\.isOnline).map(\.id) ?? []
        ask { link throws(ProxmoxError) in for node in nodes { _ = try await link.run(job, on: node) } }
    }
}
