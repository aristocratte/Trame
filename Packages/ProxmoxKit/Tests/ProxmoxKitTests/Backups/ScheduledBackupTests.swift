import Foundation
import Testing
@testable import ProxmoxKit

struct ScheduledBackupTests {
    private static let list = "GET /cluster/backup"
    private static let entry = #"""
    {"id":"backup-5e1f0c2a-77b1","type":"vzdump","enabled":1,"schedule":"mon..fri 02:30","next-run":1798686600,"storage":"local","mode":"snapshot","compress":"zstd",
     "all":1,"exclude":"108,101","notes-template":"{{guestname}}\\nsur {{node}}","prune-backups":{"keep-daily":"7","keep-weekly":"4"},"fleecing":{"enabled":1,"storage":"local-lvm"},
     "performance":{"max-workers":4,"pbs-entries-max":2000000},"exclude-path":["/var/cache/*","*.iso"],"mailto":"moi@exemple.fr","mailnotification":"failure","quiet":1}
    """#

    private func job(_ json: String = entry) async throws -> BackupJob {
        try #require(try await StubServer(Self.list, .data("[\(json)]")).client.backupJobs().first)
    }

    @Test func `reads a job`() async throws {
        let job = try await job()
        #expect(job.id == "backup-5e1f0c2a-77b1")
        #expect(job.isOn)
        #expect(job.machines == .all(except: [101, 108]))
        #expect(job.destination == .storage("local"))
        #expect(job.nextRun == Date(timeIntervalSince1970: 1_798_686_600))
        #expect(job.notes == "{{guestname}}\nsur {{node}}")
        #expect(job.retention == Retention([.daily: 7, .weekly: 4]))
        #expect(job.effort.writeCache == "local-lvm")
        #expect(job.effort.workers == 4)
        #expect(job.effort.filesInMemory == 2_000_000)
        #expect(job.skippedPaths == ["/var/cache/*", "*.iso"])
        #expect(job.recipients == "moi@exemple.fr")
        #expect(job.tellsFailuresOnly)
    }

    @Test func `what is not written is as Proxmox has it`() async throws {
        let job = try await job(#"{"id":"a:1","type":"vzdump","schedule":"daily","vmid":"100, 109"}"#)
        #expect(job.isOn)
        #expect(job.machines == .only([100, 109]))
        #expect(job.destination == .storage("local"))
        #expect(job.compression == .none)
        #expect(job.mode == .snapshot)
        #expect(job.retention == nil)
        #expect(job.skipsTemporaryFiles)
        #expect(!job.catchesUp)
        #expect(job.effort == .init())
        #expect(job.nextRun == nil)
    }

    @Test func `a new one`() async throws {
        let time = try #require(Rhythm.Time(hour: 3, minute: 0))
        var job = BackupJob(id: "backup-1", machines: .all(except: []), destination: .storage("local"), schedule: Rhythm.everyDay(at: time).schedule)
        job.retention = Retention([.last: 3])
        job.notes = "{{guestname}}\nchaque nuit"
        job.skippedPaths = ["/var/cache/*", "/srv/tmp"]
        let server = try StubServer("POST /cluster/backup", .data("null"))
        try await server.client.add(job)
        #expect(server.requests.first?.body == "id=backup-1&all=1&compress=zstd&enabled=1&mode=snapshot&notes-template=\(#"{{guestname}}\nchaque nuit"#.percentEncoded)"
            + "&prune-backups=keep-last%3D3&schedule=03%3A00&storage=local&exclude-path=%2Fvar%2Fcache%2F%2A&exclude-path=%2Fsrv%2Ftmp")
    }

    /// The identifier is like those of the web interface.
    @Test func `a copy is another job with the same settings`() async throws {
        let job = try await job()
        let copy = job.copy()
        #expect(copy.id.wholeMatch(of: /backup-[0-9a-f]{8}-[0-9a-f]{4}/) != nil)
        #expect(copy.options == job.options)
        #expect(copy.skippedPaths == job.skippedPaths)
        #expect(copy.nextRun == nil)
    }

    private func change(_ edit: (inout BackupJob) -> Void) async throws -> String? {
        let job = try await job()
        var new = job
        edit(&new)
        let server = try StubServer("PUT /cluster/backup/\(job.id)", .data("null"))
        try await server.client.change(job, to: new)
        return server.requests.first?.body
    }

    @Test func `only what differs is sent`() async throws {
        #expect(try await change { _ in } == nil)
        #expect(try await change { $0.isOn = false } == "enabled=0")
        #expect(try await change { $0.schedule = "04:00" } == "schedule=04%3A00")
        #expect(try await change { $0.retention = nil } == "delete=prune-backups")
        #expect(try await change { $0.effort.workers = nil } == "performance=pbs-entries-max%3D2000000")
        #expect(try await change { $0.effort.writeCache = nil } == "delete=fleecing")
        #expect(try await change { $0.skippedPaths = [] } == "delete=exclude-path")
        #expect(try await change { $0.skippedPaths = ["a", "b"] } == "exclude-path=a&exclude-path=b")
    }

    @Test func `a selection is sent whole, and what is left of the other one goes`() async throws {
        #expect(try await change { $0.machines = .all(except: [101]) } == "all=1&exclude=101")
        #expect(try await change { $0.machines = .all(except: []) } == "all=1&delete=exclude")
        #expect(try await change { $0.machines = .only([109, 100]) } == "vmid=100%2C109&delete=all%2Cexclude")
        #expect(try await change { $0.machines = .pool("web") } == "pool=web&delete=all%2Cexclude")
    }

    /// `notes-template requires storage`
    @Test func `notes and protection go with the storage they are about`() async throws {
        #expect(try await change { $0.notes = "nuit" } == "notes-template=nuit&storage=local")
        #expect(try await change { $0.isProtected = true } == "protected=1&storage=local")
    }

    @Test func `runs now, as it would by itself`() async throws {
        var job = try await job()
        job.comment = "Chaque nuit"
        let upid = "UPID:pve:0029A489:0F29D5D6:6B308956:vzdump::root@pam!trame:"
        let server = try StubServer(["POST /nodes/pve/vzdump": [.data("\"\(upid)\""), .data("\"OK\"")]])
        #expect(try await server.client.run(job, on: "pve")?.rawValue == upid)
        #expect(try await server.client.run(job, on: "pve") == nil)
        let sent = try #require(server.requests.first).body.split(separator: "&").map { $0.prefix { $0 != "=" } }
        #expect(sent == ["all", "compress", "exclude", "fleecing", "mailnotification", "mailto", "mode", "notes-template", "performance", "prune-backups", "quiet", "storage", "exclude-path", "exclude-path"])
    }

    @Test func `takes the machines it says`() async throws {
        let (web, base) = (Machine.sample(.container, id: 100), Machine.sample(.virtualMachine, id: 101))
        var job = try await job(), pool = ResourcePool("web")
        pool.machines = [100]
        #expect(job.takes(web) && !job.takes(base))
        job.machines = .only([101])
        #expect(!job.takes(web) && job.takes(base))
        job.machines = .pool("web")
        #expect(job.takes(web, from: [pool]) && !job.takes(web))
        job.node = "ailleurs"
        #expect(!job.takes(web, from: [pool]))
    }

    @Test func `says what it leaves out, and which machines are gone`() async throws {
        let server = try StubServer("GET /cluster/backup/backup-5e1f0c2a-77b1/included_volumes", .data(#"""
        {"children":[{"id":120,"type":"unknown","leaf":1},
         {"id":109,"type":"lxc","name":"web","leaf":0,"children":[{"id":"109:rootfs","name":"local-lvm:vm-109-disk-0","included":1,"reason":"rootfs","leaf":1},
          {"id":"109:mp0","name":"/mnt/photos","included":0,"reason":"not a volume","leaf":1}]}]}
        """#))
        #expect(try await server.client.contents(of: await job()) == [
            BackupContent(id: 109, isGone: false, disks: [.init(id: "rootfs", volume: "local-lvm:vm-109-disk-0", isTaken: true), .init(id: "mp0", volume: "/mnt/photos", isTaken: false)]),
            BackupContent(id: 120, isGone: true, disks: []),
        ])
    }

    @Test func `when a schedule comes round, and what is wrong with it`() async throws {
        let line = "GET /cluster/jobs/schedule-analyze"
        let server = try StubServer([line: [.data(#"[{"timestamp":1798660800,"utc":"Wed Dec 30 20:00:00 2026"},{"timestamp":1798747200,"utc":"Thu Dec 31 20:00:00 2026"}]"#),
                                            .refusal(status: 400, message: "Parameter verification failed.", errors: #"{"schedule":"invalid format - unable to parse calendar event"}"#)]])
        #expect(try await server.client.dates(of: "21:00", count: 2) == [1_798_660_800, 1_798_747_200].map(Date.init(timeIntervalSince1970:)))
        #expect(server.requests.first?.query == "schedule=21%3A00&iterations=2")
        await #expect(throws: ProxmoxError.rejected("Parameter verification failed.\nschedule: invalid format - unable to parse calendar event")) {
            try await server.client.dates(of: "demain", count: 2)
        }
    }

    @Test func `how many are kept when a job does not say`() async throws {
        let local = Storage(id: "pve/local", name: "local", node: "pve", isShared: false, usage: nil, accepts: [.backup])
        let server = try StubServer("GET /nodes/pve/vzdump/defaults", .data(#"{"all":0,"compress":"0","prune-backups":"keep-last=2","storage":"local"}"#))
        #expect(try await server.client.usualRetention(on: local) == Retention([.last: 2]))
    }
}
