import ProxmoxKit
import Testing
@testable import Trame

@Suite(.timeLimit(.minutes(1)))
struct ServerSessionTests {
    private let link = ScriptedLink()
    private let session: ServerSession
    private let machine = Machine.sample(id: 109)

    init() {
        session = ServerSession(name: "test", link: link)
    }

    @Test func `a job shows until it ends`() async throws {
        async let job: Void = session.launch(.power(.start), on: machine)
        await link.waitForLaunches(1)
        #expect(session.jobs[109]?.isRunning == true)
        #expect(session.jobs[110] == nil)
        try await link.end(0, with: .succeeded)
        await job
        #expect(session.jobs[109] == nil)
        #expect(session.endedJobs[109] == 1)
    }

    @Test func `a machine does one thing at a time`() async throws {
        async let shutdown: Void = session.launch(.power(.shutdown), on: machine)
        await link.waitForLaunches(1)
        await session.launch(.backUp(BackupOptions(storage: "local")), on: machine)
        #expect(await link.launched == [.power(.shutdown)])
        try await link.end(0, with: .succeeded)
        await shutdown
    }

    @Test func `cutting the power takes over from a shutdown that hangs`() async throws {
        async let shutdown: Void = session.launch(.power(.shutdown), on: machine)
        await link.waitForLaunches(1)
        async let stop: Void = session.launch(.power(.stop), on: machine)
        await link.waitForLaunches(2)

        // Proxmox aborts the first one. Its failure is not news.
        try await link.end(0, with: .cutShort)
        await shutdown
        #expect(session.jobs[109]?.action == .power(.stop))
        #expect(session.jobs[109]?.isRunning == true)

        try await link.end(1, with: .succeeded)
        await stop
        #expect(session.jobs[109] == nil)
    }

    @Test func `a failure stays until it has been read`() async throws {
        async let job: Void = session.launch(.power(.start), on: machine)
        await link.waitForLaunches(1)
        session.dismissFailure(of: 109)
        #expect(session.jobs[109]?.isRunning == true)
        try await link.end(0, with: .failed("no space left"))
        await job
        #expect(session.jobs[109]?.failure == "no space left")
        session.dismissFailure(of: 109)
        #expect(session.jobs[109] == nil)
    }

    @Test func `a job Proxmox refuses to start is a failure too`() async {
        await link.refuse(with: .forbidden("VM.PowerMgmt"))
        await session.launch(.power(.start), on: machine)
        #expect(session.jobs[109]?.failure == "Droit manquant : VM.PowerMgmt")
    }

    /// 110 stands for the machine being made, and 109 for the one the backup is from.
    @Test func `a backup restored beside its machine keeps the new one busy, and leaves the other alone`() async throws {
        let restore = MachineJob.restoreBackup("local:backup/a", to: .newMachine(110, keepsAddresses: false))
        async let job: Void = session.launch(restore, on: machine)
        await link.waitForLaunches(1)
        #expect(session.jobs[110]?.isRunning == true)
        #expect(session.jobs[109] == nil)
        try await link.end(0, with: .failed("no space left"))
        await job
        #expect(session.jobs[110]?.failure == "no space left")
        #expect(session.endedJobs == [110: 1])
    }

    @Test func `a machine that is not there to say why it could not be made leaves it to the one it comes from`() async throws {
        async let job: Void = session.launch(.restoreBackup("local:backup/a", to: .newMachine(111, keepsAddresses: false)), on: machine)
        await link.waitForLaunches(1)
        try await link.end(0, with: .failed("no space left"))
        await job
        #expect(session.jobs[111] == nil)
        #expect(session.jobs[109]?.failure == "no space left")

        // This number is taken: that machine has nothing to do with it.
        await link.refuse(with: .rejected("CT 110 already exists"))
        await session.launch(.restoreBackup("local:backup/a", to: .newMachine(110, keepsAddresses: false)), on: machine)
        #expect(session.jobs[110] == nil)
        #expect(session.jobs[109]?.failure == "CT 110 already exists")
    }

    @Test func `deleting says whether the volume is gone`() async {
        let volume = Volume.backup("local:backup/a", of: 109, at: 1)
        #expect(await session.delete(volume, from: .sample("local")))
        #expect(session.deletions.isEmpty)
        await link.refuse(with: .rejected("volume is protected"))
        #expect(await session.delete(volume, from: .sample("local")) == false)
        #expect(session.deletions[volume.id] == .failed("volume is protected"))
    }
}
