import ProxmoxKit
import Testing
@testable import Trame

private nonisolated extension Storage {
    static func disks(_ name: String, on node: String = "aris", isShared: Bool = false, holdsFiles: Bool = false, free: Int64 = 100) -> Storage {
        Storage(
            id: isShared ? name : "\(node)/\(name)", name: name, node: node, isShared: isShared, usage: Usage(used: 0, total: free << 30),
            accepts: holdsFiles ? [.virtualMachineDisk, .containerDisk, .backup] : [.virtualMachineDisk, .containerDisk]
        )
    }
}

private nonisolated extension Machine {
    static let on = State.running(.init(processor: 0, memory: 1, memoryOnHost: 1, disk: nil, uptime: .seconds(60), received: 0, sent: 0))

    static func virtual(_ state: State = on) -> Machine {
        Machine(id: 110, node: "aris", kind: .virtualMachine, name: "web", state: state, limits: .init(cores: 2, memory: 2, disk: 2), tags: [], lock: nil)
    }
}

struct CloneChoicesTests {
    @Test func `on a storage made of files, a clone is written so that it can have snapshots`() {
        var draft = CloneDraft(of: .virtual(), beside: [])
        draft.number = "111"
        draft.put(on: .disks("nas", holdsFiles: true))
        draft.bandwidth = 51_200
        #expect(draft.options(beside: [])?.format == .qcow2)
        #expect(draft.options(beside: [])?.bandwidth == 51_200)
        draft.put(on: .disks("rapide"))
        #expect(draft.options(beside: [])?.format == nil)
    }

    @Test func `another host may not reach the storage that was chosen`() {
        var draft = CloneDraft(of: .virtual(), beside: [])
        draft.number = "111"
        draft.put(on: .disks("nas", holdsFiles: true))
        draft.send(to: "pve2")
        let options = draft.options(beside: [])
        #expect(options?.node == "pve2")
        #expect(options?.storage == nil && options?.format == nil)
    }

    @Test func `a clone that copies nothing has nothing to say of how to copy`() {
        var draft = CloneDraft(of: .virtual(.template), beside: [])
        draft.number = "111"
        draft.put(on: .disks("nas", holdsFiles: true))
        (draft.bandwidth, draft.pool) = (1024, "lab")
        var expected = CloneOptions(id: 111, name: "web-copie", isFull: false)
        expected.pool = "lab"
        #expect(draft.options(beside: []) == expected)
    }
}

struct DiskMoveTests {
    private let storages = [Storage.disks("local-lvm"), .disks("nas", holdsFiles: true, free: 900), .disks("rapide", free: 400)]

    private func draft(_ volume: String, _ kind: Machine.Kind = .virtualMachine, use: Disk.Use = .data) -> DiskMoveDraft {
        DiskMoveDraft(Disk(id: "scsi0", volume: volume, size: 1 << 30, use: use), of: kind, among: storages)
    }

    @Test func `a disk goes where there is the most room, in the format that keeps snapshots`() {
        var draft = draft("local-lvm:vm-110-disk-0")
        #expect(draft.job == .convertDisk("scsi0", to: .qcow2, on: "nas", deletesOriginal: false))
        draft.put(on: storages[2])
        #expect(draft.formats.isEmpty)
        #expect(draft.job == .moveDisk("scsi0", to: "rapide", deletesOriginal: false))
    }

    @Test func `on its own storage, a disk only changes format`() {
        var draft = draft("nas:110/vm-110-disk-0.qcow2")
        draft.put(on: storages[1])
        #expect(draft.formats == [.raw, .vmdk])
        #expect(draft.job == .convertDisk("scsi0", to: .raw, on: "nas", deletesOriginal: false))
    }

    @Test func `what is not a file for Proxmox has no format to choose`() {
        #expect(draft("local-lvm:vm-109-disk-0", .container).job == .moveDisk("scsi0", to: "nas", deletesOriginal: false))
        #expect(draft("local-lvm:vm-110-disk-1", use: .trustedModule).formats.isEmpty)
    }

    @Test func `the storage of a disk is only offered when it can be converted there`() {
        let snapshot = ClusterSnapshot(nodes: [], machines: [], storages: storages)
        func names(_ volume: String, _ kind: Machine.Kind = .virtualMachine) -> [String] {
            let machine = Machine(id: 1, node: "aris", kind: kind, name: "", state: .stopped, limits: .init(cores: 1, memory: 1, disk: 1), tags: [], lock: nil)
            return snapshot.destinations(of: Disk(id: "scsi0", volume: volume, size: 1, use: .data), in: machine).map(\.name)
        }
        #expect(names("local-lvm:vm-1-disk-0") == ["nas", "rapide"])
        #expect(names("nas:1/vm-1-disk-0.raw") == ["local-lvm", "nas", "rapide"])
        #expect(names("nas:1/vm-1-disk-0.raw", .container) == ["local-lvm", "rapide"])
    }
}

struct ShutdownTests {
    @Test func `nothing is said of terms that are the usual ones`() {
        #expect(ShutdownTerms().job == .power(.shutdown))
        #expect(ShutdownTerms(delay: 180).job == .shutDown(ShutdownTerms(delay: 180)))
    }

    @Test func `the power can be cut in the middle of a shutdown, whatever its terms`() {
        let situation = Situation(machine: .virtual(), job: .shutDown(ShutdownTerms(cutsPower: true)), hasOtherNode: false)
        #expect(MachineCommand.allCases.filter(situation.allows) == [.stop])
    }

    /// A machine that has just been made, with nothing on its disk.
    @Test(arguments: [(false, "VM quit/powerdown failed - got timeout", true), (true, nil, false)] as [(Bool, String?, Bool)])
    func `one that does not answer stays on, or loses its power`(cutsPower: Bool, failure: String?, isStillOn: Bool) async throws {
        let link = RecordedLink(pace: 0)
        let session = ServerSession(name: "aris", link: link)
        let order = MachineOrder(
            id: 101, node: "aris", base: .virtualMachine, configuration: Configuration(["name": "vide", "memory": "512", "scsi0": "local-lvm:4"]), startsAfter: false
        )
        _ = try await link.outcome(of: link.create(order))
        await session.refresh()
        let machine = try #require(session.snapshot?.machine(101))
        await session.launch(.power(.start), on: machine)
        await session.launch(.shutDown(ShutdownTerms(delay: 5, cutsPower: cutsPower)), on: try #require(session.snapshot?.machine(101)))
        #expect(session.jobs[101]?.failure == failure)
        await session.refresh()
        #expect((session.listed?.machine(101)?.load != nil) == isStillOn)
    }
}

struct MonitorTests {
    @Test func `the arrows go back through what was typed, and out again`() {
        var transcript = MonitorTranscript()
        #expect(transcript.recall(-1) == nil)
        _ = transcript.ask("info status")
        let last = transcript.ask("info block")
        transcript.answer(last, with: .ready("scsi0"))
        // Down from what is being typed would lose it.
        #expect(transcript.recall(1) == nil)
        #expect(transcript.recall(-1) == "info block")
        #expect(transcript.recall(-1) == "info status")
        #expect(transcript.recall(-1) == nil)
        #expect(transcript.recall(1) == "info block")
        #expect(transcript.recall(1) == "")
        #expect(transcript.exchanges.map(\.answer.value) == [nil, "scsi0"])
    }

    @Test(arguments: [("quit", .stop), ("  q ", .stop), ("system_reset", .reset), ("info qtree", nil), ("cont", nil)] as [(String, MachineCommand?)])
    func `a command that stops the machine dead is recognised`(command: String, meaning: MachineCommand?) {
        #expect(MonitorTranscript.cut(by: command) == meaning)
    }

    @Test func `only a virtual machine that is on has a monitor`() throws {
        #expect(Situation(machine: .virtual(), job: nil, hasOtherNode: false).allows(.openMonitor))
        #expect(Situation(machine: .virtual(.stopped), job: nil, hasOtherNode: false).refusal(of: .openMonitor) == "Elle est éteinte")
        #expect(Situation(machine: .sample(id: 109), job: nil, hasOtherNode: false).refusal(of: .openMonitor) == "Pour les machines virtuelles")
    }

    @Test func `what is told to the monitor happens to the machine`() async throws {
        let link = RecordedLink(pace: 0)
        func machine() async throws -> Machine { try #require(await link.snapshot().machines.first { $0.id == 110 }) }
        #expect(try await link.monitor("info status", of: machine()) == "VM status: running")
        _ = try await link.monitor("stop", of: machine())
        #expect(try await link.monitor("info status", of: machine()) == "VM status: paused")
        _ = try await link.monitor("quit", of: machine())
        #expect(try await machine().state == .stopped)
        #expect(try await link.monitor("info status", of: machine()) == "ERROR: VM 110 not running")
    }
}

struct MigrationTests {
    private let disks = [
        Disk(id: "scsi0", volume: "local-lvm:vm-110-disk-0", size: 30 << 30, use: .data), Disk(id: "scsi1", volume: "nas:vm-110-disk-1", size: 500 << 30, use: .data),
    ]

    private func node(_ name: String, isOnline: Bool = true) -> Node {
        let usage = Usage(used: 0, total: 1)
        return Node(id: name, state: isOnline ? .online(.init(processor: 0, cores: 4, memory: usage, systemDisk: usage, uptime: .zero)) : .offline)
    }

    private func plan(_ machine: Machine = .virtual()) -> MigrationPlan {
        MigrationPlan(machine: machine, disks: disks, snapshot: ClusterSnapshot(
            nodes: [node("aris"), node("pve2"), node("pve3"), node("pve4", isOnline: false)], machines: [machine],
            storages: [
                .disks("local-lvm"), .disks("nas", isShared: true), .disks("data", on: "pve2", free: 200), .disks("petit", on: "pve2", free: 20),
                .disks("local-lvm", on: "pve3"), .disks("local-lvm", on: "pve4"),
            ]
        ))
    }

    @Test func `while it runs, a virtual machine goes to whatever storage takes its disks`() {
        var plan = plan()
        #expect(plan.destination == "pve2")
        #expect(plan.localSize == 30 << 30)
        #expect(plan.job == .migrate(to: "pve2", whileRunning: true, localDisks: ["local-lvm": "data"]))
        plan.moves["local-lvm"] = "petit"
        #expect(plan.job == .migrate(to: "pve2", whileRunning: true, localDisks: ["local-lvm": "petit"]))
        // The name chosen for a host means nothing on another.
        plan.chosen = "pve3"
        #expect(plan.job == .migrate(to: "pve3", whileRunning: true, localDisks: ["local-lvm": "local-lvm"]))
    }

    @Test func `turned off, its disks need a storage of the same name`() {
        let plan = plan(.virtual(.stopped))
        #expect(plan.missing(on: "pve2") == ["local-lvm"])
        #expect(plan.destination == "pve3")
        #expect(plan.job == .migrate(to: "pve3", whileRunning: false, localDisks: ["local-lvm": "local-lvm"]))
    }

    @Test func `what Proxmox finds in the way counts`() {
        var (plan, outlook) = (plan(), MigrationOutlook())
        outlook.missing = ["pve2": ["local-lvm", "carte-graphique"]]
        plan.outlook = outlook
        // Its disk can go elsewhere, the card cannot.
        #expect(plan.missing(on: "pve2") == ["carte-graphique"])
        #expect(plan.destination == "pve3")
        outlook.devices = ["usb0"]
        plan.outlook = outlook
        #expect(plan.job == nil)
    }

    @Test func `a machine whose disks are all shared takes nothing along`() {
        let plan = MigrationPlan(machine: .virtual(), disks: [disks[1]], snapshot: plan().snapshot)
        #expect(plan.job == .migrate(to: "pve2", whileRunning: true, localDisks: nil))
    }
}
