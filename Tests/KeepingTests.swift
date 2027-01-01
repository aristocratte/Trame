import Foundation
import ProxmoxKit
import Testing
@testable import Trame

struct LineageTests {
    private func snapshot(_ name: String, at day: Double, from parent: String? = nil) -> Snapshot {
        Snapshot(id: name, takenAt: Date(timeIntervalSince1970: day * 86_400), notes: nil, holdsMemory: false, parent: parent)
    }

    @Test func `what led to the present stays in one lane`() {
        let lineage = Lineage([snapshot("a", at: 1), snapshot("b", at: 2, from: "a")], origin: "b")
        #expect(lineage.present == .init(lane: 0, isPast: true))
        #expect(lineage.steps.map(\.id) == ["b", "a"])
        #expect(lineage.steps.map(\.lane) == [0, 0])
        #expect(lineage.steps[0].leaving == .init(lane: 0, isPast: true))
        #expect(lineage.steps[1].leaving == nil)
        #expect(lineage.laneCount == 1)
    }

    /// Taken in the order a, b, c. Somebody then went back to a, and took d.
    @Test func `going back and taking another one opens a branch`() throws {
        let lineage = Lineage([snapshot("a", at: 1), snapshot("b", at: 2, from: "a"), snapshot("c", at: 3, from: "b"), snapshot("d", at: 4, from: "a")], origin: "d")
        #expect(lineage.steps.map(\.id) == ["d", "c", "b", "a"])
        #expect(lineage.steps.map(\.lane) == [0, 1, 1, 0])
        #expect(lineage.steps[1].passing == [.init(lane: 0, isPast: true)])
        let root = try #require(lineage.steps.last)
        #expect(root.arriving == [.init(lane: 0, isPast: true), .init(lane: 1, isPast: false)])
        #expect(lineage.laneCount == 2)
    }

    @Test func `the machine can come from none of those that are left`() {
        let lineage = Lineage([snapshot("a", at: 1)], origin: nil)
        #expect(lineage.present == nil)
        #expect(lineage.steps.first?.arriving.isEmpty == true)
    }

    @Test func `nothing comes before what was taken from it, even if the clock went back`() {
        let lineage = Lineage([snapshot("a", at: 9), snapshot("b", at: 2, from: "a")], origin: "b")
        #expect(lineage.steps.map(\.id) == ["b", "a"])
    }

    @Test func `a file edited by hand cannot make it run in circles`() {
        let lineage = Lineage([snapshot("a", at: 1, from: "b"), snapshot("b", at: 2, from: "a"), snapshot("c", at: 3, from: "c")], origin: "a")
        #expect(Set(lineage.steps.map(\.id)) == ["a", "b", "c"])
        #expect(lineage.steps.count == 3)
    }
}

struct SnapshotNameTests {
    @Test(arguments: [
        ("Avant mise à jour", "Avant-mise-a-jour"), ("l’été", "l-ete"), ("cœur", "coeur"), ("v1.2", "v1-2"), ("propre_2", "propre_2"), ("🚀ok", "ok"),
    ])
    func `what people type becomes a name Proxmox takes`(typed: String, name: String) {
        #expect(SnapshotName.spelled(typed) == name)
    }

    @Test(arguments: [
        ("", .empty), ("a", .unfinished("Deux caractères au moins")), ("avant-mise-a-jour", .valid), ("propre", .wrong("Ce nom est déjà pris")),
        ("2026", .wrong("Un nom commence par une lettre")), ("current", .wrong("Proxmox garde ce nom pour lui")),
        ("a-name-of-more-than-the-forty-letters-allowed", .wrong("40 caractères au plus")),
    ] as [(String, TypingCheck)])
    func `a name that cannot be used says why`(name: String, check: TypingCheck) {
        #expect(SnapshotName.check(name, among: ["propre"]) == check)
    }
}

struct BackupDaysTests {
    private let calendar: Calendar
    /// 28 December 2026, at noon.
    private let today = Date(timeIntervalSince1970: 1_798_459_200)

    init() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        self.calendar = calendar
    }

    /// Backups are given by their age in days.
    private func days(_ count: Int, _ ages: [Double] = [], today: Date? = nil) -> BackupDays {
        let today = today ?? self.today
        return BackupDays(count: count, backups: ages.map { today.addingTimeInterval(-$0 * 86_400) }, today: today, calendar: calendar)
    }

    @Test func `the last stroke is today, and two backups of a day share one`() {
        #expect(days(30, [0, 0.2, 1, 29]).kept == [29, 28, 0])
    }

    @Test func `what is older than the first stroke is left out`() {
        #expect(days(30, [30, 400]).kept.isEmpty)
    }

    @Test func `months are named where they start, unless it is too close to today`() {
        #expect(days(60).months == [.init(day: 2, title: "nov."), .init(day: 32, title: "déc.")])
        #expect(days(27).months.isEmpty)
        // On 10 December.
        #expect(days(60, today: today.addingTimeInterval(-18 * 86_400)).months.map(\.title) == ["nov."])
    }
}

@Suite(.timeLimit(.minutes(1)))
struct NewMachineTests {
    /// The backup the server had of 109, on the copy.
    @Test func `the new machine and the task that makes it can be shown as soon as the job is taken`() async throws {
        let session = ServerSession(name: "aris", link: RecordedLink(pace: 0))
        await session.refresh()
        let original = try #require(session.snapshot?.machine(109))
        let job = MachineJob.restoreBackup("local:backup/vzdump-lxc-109-2026_10_27-02_41_00.tar.zst", to: .newMachine(101, keepsAddresses: false))
        var subject: String?
        await session.launch(job, on: original) { task in
            if session.snapshot?.machine(101) != nil { subject = session.tasks.first { $0.id == task }?.subject }
        }
        #expect(subject == "101")
        #expect(session.snapshot?.machine(101)?.name == "labo-intranet-dev")
        #expect(session.jobs.isEmpty)
        #expect(session.endedJobs == [101: 1])
    }

    @Test func `a number has to be free, and in the range of Proxmox`() {
        let others = [Machine.sample(id: 109)]
        #expect(NewMachineDraft(number: "101").target(beside: others) == .newMachine(101, keepsAddresses: false))
        #expect(NewMachineDraft(number: "101", hasNewAddresses: false).target(beside: others) == .newMachine(101, keepsAddresses: true))
        for (number, check) in [("", TypingCheck.empty), ("99", .wrong("Un nombre à partir de 100")), ("web", .wrong("Un nombre à partir de 100")), ("109", .wrong("Pris par web"))] {
            #expect(NewMachineDraft(number: number).check(beside: others) == check)
            #expect(NewMachineDraft(number: number).target(beside: others) == nil)
        }
    }

    @Test func `a name is only looked at once there is one`() {
        #expect(NewMachineDraft(name: "mon web", number: "101").target(beside: []) == nil)
        #expect(NewMachineDraft(name: "web-2", number: "101").target(beside: []) != nil)
    }

    @Test func `an address given by the network is not one the copy keeps`() {
        func addresses(_ card: String) -> [String] { Configuration(["net0": card]).fixedAddresses(in: .container) }
        #expect(addresses("name=eth0,bridge=vmbr0,ip=192.168.1.74/24") == ["192.168.1.74"])
        #expect(addresses("name=eth0,bridge=vmbr0,ip=dhcp").isEmpty)
        #expect(addresses("name=eth0,bridge=vmbr0").isEmpty)
    }
}

struct RestoreTuningTests {
    private func storage(_ name: String, free: Int64) -> Storage {
        Storage(id: "aris/\(name)", name: name, node: "aris", isShared: false, usage: Usage(used: 0, total: free), accepts: [.virtualMachineDisk])
    }

    private let held = Configuration(["scsi0": "ancien:vm-110-disk-0,size=8G", "ide2": "local:iso/debian.iso,media=cdrom"])

    @Test func `disks whose storage is gone have to go somewhere else`() {
        let disks = RestoredDisks(held, on: [storage("petit", free: 1), storage("grand", free: 2)])
        #expect(disks.areHomeless && disks.hasChoice)
        #expect(disks.roomiest?.name == "grand")
        #expect(disks.size == 8 << 30)
    }

    @Test func `there is nothing to choose with one storage, nor before the backup has been read`() {
        #expect(RestoredDisks(held, on: [storage("ancien", free: 1)]).hasChoice == false)
        #expect(RestoredDisks(held, on: [storage("ancien", free: 1), storage("nas", free: 1)]).hasChoice)
        #expect(RestoredDisks(nil, on: [storage("ancien", free: 1), storage("nas", free: 1)]).hasChoice == false)
    }

    @Test func `nothing is said of what is as in the backup`() {
        #expect(MachineJob.restoring("local:backup/a", to: .sameMachine, with: RestoreChanges()) == .restoreBackup("local:backup/a", to: .sameMachine))
        var changes = RestoreChanges()
        changes.cores = 2
        let job = MachineJob.restoring("local:backup/a", to: .sameMachine, with: changes)
        #expect(job.backupComingBack == "local:backup/a")
        #expect(MachineJob.restoring("local:backup/a", to: .newMachine(101, keepsAddresses: true), with: changes).backupComingBack == nil)
    }

    @Test(arguments: [("pbs:backup/vm/110/2026-12-28T03:00:00Z", true), ("pbs:backup/ct/109/2026-12-28T03:00:00Z", false), ("nas:backup/vzdump-qemu-110-a.vma.zst", false)])
    func `only a virtual machine on a backup server can run while it is copied`(id: String, canRun: Bool) {
        #expect(Volume.backup(id, of: 110, at: 0).canRunMeanwhile == canRun)
    }

    @Test func `the new machine has what was changed, and the backup still says what it said`() async throws {
        let nas = Storage(id: "aris/nas", name: "nas", node: "aris", isShared: false, usage: Usage(used: 0, total: 1 << 40), accepts: [.virtualMachineDisk, .backup])
        let link = RecordedLink(pace: 0, with: [nas])
        let machine = try #require(await link.snapshot().machines.first { $0.id == 110 })
        _ = try await link.outcome(of: link.launch(.backUp(BackupOptions(storage: "nas")), on: machine))
        let backup = try #require(await link.volumes(on: nas).first { $0.kind == .backup })
        let text = try await link.configuration(in: backup.id, on: "aris")

        var changes = RestoreChanges()
        (changes.storage, changes.name, changes.cores, changes.memory) = ("nas", "essai", 2, 4 << 30)
        #expect(try await link.outcome(of: link.launch(.restoreChanged(backup.id, to: .newMachine(101, keepsAddresses: false), changes), on: machine)) == .succeeded)
        let made = try #require(await link.snapshot().machines.first { $0.id == 101 })
        let setup = try await link.setup(of: made).current
        #expect(made.name == "essai")
        #expect(setup[.cores] == 2 && setup[.memory] == 4 << 30)
        #expect(Set(setup.disks.compactMap(\.storage)) == ["nas"])
        #expect(try await link.configuration(in: backup.id, on: "aris") == text)
    }
}

struct FoldersLeftOutTests {
    @Test func `restoring a container empties the volumes its backups leave out, not the folders of the host`() {
        let configuration = Configuration([
            "rootfs": "local-lvm:vm-109-disk-0,size=32G", "mp0": "local-lvm:vm-109-disk-1,mp=/srv/media,size=200G",
            "mp1": "local-lvm:vm-109-disk-2,mp=/var/lib/postgresql,backup=1,size=20G", "mp2": "/mnt/nas,mp=/mnt/nas",
        ])
        #expect(configuration.foldersLeftOut == ["/srv/media"])
    }
}

struct TaskTests {
    /// Tasks that ended one after the other, an hour apart, newest first.
    private func tasks(_ kinds: [(kind: String, subject: String?, failure: String?)]) throws -> [TaskRecord] {
        try kinds.enumerated().map { rank, task in
            let start = Date(timeIntervalSince1970: 1_798_459_200 - Double(rank) * 3600)
            return TaskRecord(
                id: try TaskID(parsing: "UPID:pve:\(String(format: "%08X", rank)):00000000:6B308956:\(task.kind):\(task.subject ?? ""):root@pam:"),
                kind: task.kind, subject: task.subject, user: "root@pam", startedAt: start,
                state: .ended(at: start.addingTimeInterval(2), task.failure.map(TaskOutcome.failed) ?? .succeeded)
            )
        }
    }

    @Test func `the same success again and again takes one line, a failure always has its own`() throws {
        let update = (kind: "aptupdate", subject: String?.none, failure: String?.none)
        let failed = (kind: "aptupdate", subject: String?.none, failure: Optional("exit code 100"))
        let start = (kind: "vzstart", subject: Optional("109"), failure: String?.none)
        let stretches = TaskStretch.folding(try tasks([update, update, update, failed, update, update, start]))
        #expect(stretches.map(\.tasks.count) == [3, 1, 1, 1, 1])
        #expect(stretches[1].latest.failure == "exit code 100")
    }

    /// One an hour, over 40 days. A window shows about 20 lines.
    @Test func `a long history is cut by month, a short one is not`() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let long = try tasks((0..<960).map { (kind: $0 % 2 == 0 ? "vzstart" : "vzstop", subject: "109", failure: nil) })
        let groups = TaskGroup.grouping(long, in: calendar)
        #expect(groups.map { calendar.component(.month, from: $0.month ?? .distantPast) } == [12, 11])
        #expect(groups.flatMap(\.stretches).flatMap(\.tasks).map(\.id) == long.map(\.id))
        #expect(TaskGroup.grouping(Array(long.prefix(20)), in: calendar).map(\.month) == [nil])
    }

    @Test func `the same thing done to two machines is not a repetition`() throws {
        let starts = ["100", "109", "100", "109"].map { (kind: "vzstart", subject: Optional($0), failure: String?.none) }
        #expect(TaskStretch.folding(try tasks(starts)).count == 4)
    }

    @Test func `filters add up`() throws {
        let list = try tasks([("vzdump", "109", "job errors"), ("vzdump", "110", nil), ("vzstart", "108", "startup failed")])
        #expect(list.filter(TaskFilter(family: .backups).accepts).count == 2)
        #expect(list.filter(TaskFilter(onlyFailures: true).accepts).count == 2)
        #expect(list.filter(TaskFilter(family: .backups, onlyFailures: true).accepts).map(\.subject) == ["109"])
    }

    @Test func `what was read last says how a task goes`() throws {
        let kept = try tasks([("vzdump", "109", nil), ("vzstart", "109", nil)])
        let recent = [TaskRecord(id: kept[0].id, kind: "vzdump", subject: "109", user: "root@pam", startedAt: kept[0].startedAt, state: .running)]
        let updated = kept.updated(with: recent)
        #expect(updated.map(\.id) == kept.map(\.id))
        #expect(updated.map(\.isRunning) == [true, false])
    }

    @Test(arguments: [("109", 109), ("109@local", 109), ("110-scsi1>109-scsi1", 110), ("networking", nil), ("3par", nil)] as [(String, Int?)])
    func `a task says which machine it is about`(subject: String, machine: Int?) throws {
        #expect(try tasks([("imgdel", subject, nil)]).first?.machine == machine)
    }

    @Test(arguments: [
        ("INFO:  12% (9.6 GiB of 80.0 GiB) in 21s, read: 467.7 MiB/s, write: 213.0 MiB/s", 0.12),
        ("progress 45% (read 858993459 bytes, duration 2 sec)", 0.45),
        ("drive-scsi0: transferred 1.0 GiB of 80.0 GiB (1.25%) in 3s", 0.0125),
        ("  3072K ........ ........ ........ ........  7% 35.3M 17s", 0.07),
        ("INFO: backup is sparse: 38.40 GiB (48%) total zero data", nil),
    ] as [(String, Double?)])
    func `how far a task is comes from what it writes`(line: String, share: Double?) {
        #expect(TaskProgress.share(in: ["starting", line, "INFO: and then"]) == share)
    }

    @Test func `a console left as the host went off is no failure, a backup is`() throws {
        func cut(_ kind: String) throws -> TaskRecord {
            let start = Date(timeIntervalSince1970: 1_798_650_000)
            return TaskRecord(id: try TaskID(parsing: "UPID:pve:0000ABCD:00000001:6B308956:\(kind):109:root@pam:"), kind: kind, subject: "109", user: "root@pam", startedAt: start, state: .ended(at: start + 60, .cutShort))
        }
        #expect(try cut("vncproxy").failure == nil)
        #expect(try cut("vzdump").failure == "Interrompue avant la fin")
    }

    @Test func `a backup that failed says why, not only that it did`() throws {
        let log = ["INFO: Starting Backup of VM 109 (lxc)", "ERROR: Backup of VM 109 failed - No space left on device", "TASK ERROR: job errors"]
        let failed = try tasks([("vzdump", "109", "job errors"), ("vzstart", "109", "got timeout"), ("vzdump", "109", nil)])
        #expect(failed.map { $0.failure(in: log) } == ["No space left on device", "got timeout", nil])
        #expect(failed[0].failure(in: []) == "job errors")
    }

    @Test func `what matters in a log stands out`() {
        #expect(LogLine("INFO: Starting Backup of VM 109 (lxc)").tone == .plain)
        #expect(LogLine("INFO: Starting").prefix == "INFO: ")
        #expect(LogLine("ERROR: Backup of VM 109 failed").tone == .failure)
        #expect(LogLine("INFO: Failed at 2026-12-28 03:00:51").tone == .failure)
        #expect(LogLine("TASK ERROR: job errors").tone == .failure)
        #expect(LogLine("TASK WARNINGS: 2").tone == .warning)
        #expect(LogLine("TASK OK").tone == .good)
    }
}
