import ProxmoxKit
import Testing
@testable import Trame

struct MachineFileTests {
    private let link = ScriptedLink(
        volumes: [
            .backup("local:backup/ancienne", of: 109, at: 1), .backup("nas:backup/recente", of: 109, at: 3),
            .backup("local:backup/autre-machine", of: 110, at: 2),
        ],
        configurations: [109: Configuration(["cores": "2", "onboot": "1", "net0": "name=eth0,bridge=vmbr0"])]
    )
    private let file = MachineFile()

    private func session() async -> ServerSession {
        let session = ServerSession(name: "test", link: link)
        await session.refresh()
        return session
    }

    @Test func `backups of this machine only, from every storage, newest first`() async {
        await file.load(.sample(id: 109), from: await session())
        #expect(file.backups.value?.map(\.id) == ["nas:backup/recente", "local:backup/ancienne"])
        #expect(file.backups.value?.map(\.storage.name) == ["nas", "local"])
    }

    @Test func `what cannot be read does not hide the rest`() async {
        await file.load(.sample(id: 110), from: await session())
        guard case .failed(let reason) = file.setup else {
            Issue.record("expected the setup to have failed")
            return
        }
        #expect(reason == "not scripted")
        #expect(file.snapshots.value?.map(\.id) == ["de-110"])
    }

    @Test func `an edit shows at once and is sent only when applied`() async {
        let session = await session()
        await file.load(.sample(id: 109), from: session)
        file[.cores] = 4
        #expect(file[.cores] == 4)
        #expect(file.edited == ["cores"])
        #expect(await link.applied.isEmpty)

        await file.apply(to: .sample(id: 109), in: session)
        #expect(await link.applied.map(\.values) == [["cores": "4"]])
        #expect(file.edited.isEmpty)
        #expect(file[.cores] == 4)
    }

    @Test func `one setting can be sent at once, and what is being prepared stays`() async {
        let session = await session()
        await file.load(.sample(id: 109), from: session)
        file[.cores] = 4
        #expect(await file.set(.consoleMode, to: "shell", of: .sample(id: 109), in: session))
        #expect(await link.applied.map(\.values) == [["cmode": "shell"]])
        #expect(file.edited == ["cores"])
        #expect(file[.consoleMode] == "shell")
    }

    @Test func `putting a value back is not a change`() async {
        await file.load(.sample(id: 109), from: await session())
        file[.bridge(of: "net0")] = "vmbr1"
        #expect(file.edited == ["net0"])
        file[.bridge(of: "net0")] = "vmbr0"
        #expect(file.edited.isEmpty)
    }

    @Test func `only the setting that was changed is marked, not all those of its option`() async {
        await file.load(.sample(id: 109), from: await session())
        let (bridge, firewall) = (OptionEntry(.bridge(of: "net0"), "Pont", "network"), OptionEntry(.hasFirewall("net0"), "Pare-feu", "shield"))
        file[.bridge(of: "net0")] = "vmbr1"
        #expect(file.standing(of: "net0") == .edited)
        #expect(file.standing(of: bridge) == .edited)
        #expect(file.standing(of: firewall) == .settled)
        #expect(file.standing(of: OptionEntry(.cores, "Cœurs", "cpu")) == .settled)
    }

    @Test func `a card can be added and taken back`() async {
        await file.load(.sample(id: 109), from: await session())
        file["net1"] = "name=eth1,bridge=vmbr0"
        #expect(file.configuration.networkCards(in: .container).map(\.id) == ["net0", "net1"])
        file["net1"] = nil
        #expect(file.edited.isEmpty)
        file["net0"] = nil
        #expect(file.edited == ["net0"])
        file.discard()
        #expect(file["net0"] == "name=eth0,bridge=vmbr0")
    }

    @Test func `what somebody else changes meanwhile is kept`() async {
        let session = await session()
        await file.load(.sample(id: 109), from: session)
        file[.cores] = 4
        await link.write("0", to: "onboot", of: 109)
        await file.load(.sample(id: 109), from: session)
        #expect(file[.startsAtBoot] == false)
        #expect(file[.cores] == 4)
        await file.apply(to: .sample(id: 109), in: session)
        #expect(await link.applied.map(\.options) == [["cores"]])
    }

    @Test func `a refusal keeps the edits, and leaves with them`() async {
        let session = await session()
        await file.load(.sample(id: 109), from: session)
        file[.cores] = 4
        await link.refuse(with: .rejected("non"))
        await file.apply(to: .sample(id: 109), in: session)
        #expect(file.refusal == "non")
        #expect(file[.cores] == 4)
        file.discard()
        #expect(file.refusal == nil)
        #expect(file[.cores] == 2)
    }

    @Test func `what is being changed in a machine waits while another is on show`() async {
        let (session, files) = (await session(), MachineFiles())
        await files.file(of: 109, on: "test").load(.sample(id: 109), from: session)
        files.file(of: 109, on: "test")[.cores] = 4
        #expect(files.file(of: 110, on: "test").edited.isEmpty)
        // The same number on another server is another machine.
        #expect(files.file(of: 109, on: "autre").edited.isEmpty)
        #expect(files.file(of: 109, on: "test").edited == ["cores"])

        files.forget(allBut: [110], on: "test")
        #expect(files.file(of: 109, on: "test").edited.isEmpty)
    }
}
