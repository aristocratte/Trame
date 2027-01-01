import Foundation
import Testing
@testable import ProxmoxKit

struct BackupReportTests {
    private static let log = """
    INFO: starting new backup job: vzdump 100 109 110 --quiet 1 --storage local --mode snapshot --prune-backups 'keep-last=3' --notes-template '{{guestname}} l'\\''hiver' --compress zstd
    INFO: Starting Backup of VM 100 (lxc)
    INFO: Backup started at 2026-12-30 03:00:02
    INFO: status = running
    INFO: archive file size: 512MB
    INFO: Finished Backup of VM 100 (00:00:21)
    INFO: Starting Backup of VM 109 (lxc)
    ERROR: Backup of VM 109 failed - command 'set -o pipefail && tar cpf' failed: No space left on device
    INFO: Failed at 2026-12-30 03:04:00
    INFO: Starting Backup of VM 110 (qemu)
    INFO:  12% (9.6 GiB of 80.0 GiB) in 21s, read: 467.7 MiB/s, write: 213.0 MiB/s
    """.split(separator: "\n").map(String.init)

    @Test func `how it goes, machine by machine`() {
        let report = BackupReport(log: Self.log)
        #expect(report.machines.map(\.id) == [100, 109, 110])
        #expect(report.machines[0].outcome == .saved(size: 512 << 20))
        #expect(report.machines[1].failure == "command 'set -o pipefail && tar cpf' failed: No space left on device")
        #expect(report.machines[2].outcome == .running(share: 0.12))
        #expect(BackupReport(log: ["INFO: archive file size: 16.14GB"]).machines.isEmpty)
    }

    @Test func `reads the command back, quotes and all`() {
        let command = BackupReport(log: Self.log).command
        #expect(command["vmid"] == "100,109,110")
        #expect(command["prune-backups"] == "keep-last=3")
        #expect(command["notes-template"] == "{{guestname}} l'hiver")
    }

    private func job(_ id: String, _ options: [String: String]) -> BackupJob { BackupJob(id: id, options: options) }

    /// Wednesday 30 December 2026, 03:00:02 UTC.
    private let start = Date(timeIntervalSince1970: 1_798_599_602)

    @Test func `finds the job it comes from`() {
        let report = BackupReport(log: Self.log)
        let night = job("night", ["schedule": "03:00", "vmid": "110,100,109", "storage": "local", "prune-backups": "keep-last=3"])
        let sunday = job("sunday", ["schedule": "sun 05:00", "vmid": "100,109,110", "storage": "nas"])
        #expect(report.job(among: [sunday, night], startedAt: start, in: .gmt)?.id == "night")
        #expect(report.job(among: [sunday], startedAt: start, in: .gmt) == nil)

        // Its machines have been changed since, not its time.
        let changed = job("night", ["schedule": "03:00", "all": "1", "storage": "local"])
        #expect(report.job(among: [sunday, changed], startedAt: start, in: .gmt)?.id == "night")
        // Its time has been changed since, not the rest.
        let moved = job("night", ["schedule": "04:15", "vmid": "100,109,110", "storage": "local", "prune-backups": "keep-last=3"])
        #expect(report.job(among: [sunday, moved], startedAt: start, in: .gmt)?.id == "night")
    }

    @Test func `one made by hand comes from none`() {
        let report = BackupReport(log: ["INFO: starting new backup job: vzdump 109 --storage local --mode snapshot --remove 0"])
        let night = job("night", ["schedule": "03:00", "all": "1", "storage": "local", "prune-backups": "keep-last=3"])
        #expect(report.job(among: [night], startedAt: start, in: .gmt) == nil)
    }
}
