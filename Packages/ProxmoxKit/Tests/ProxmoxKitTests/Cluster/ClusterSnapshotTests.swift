import Testing
@testable import ProxmoxKit

struct ClusterSnapshotTests {
    private static let container = #"""
    {"type":"lxc","maxdisk":33636024320,"vmid":109,"template":0,"id":"lxc/109","name":"web","diskwrite":17606766592,"status":"running",
     "maxcpu":2,"diskread":12439289856,"node":"pve","disk":8239325184,"uptime":2593003,"netout":259724587,"maxmem":4294967296,
     "mem":1293647872,"tags":"a;b","netin":8762515810,"cpu":0.049}
    """#
    private static let onlineNode = #"""
    {"cgroup-mode":2,"cpu":0.0355,"mem":12655366144,"maxmem":16537034752,"uptime":2593063,"disk":34377404416,"node":"pve","level":"",
     "maxcpu":12,"status":"online","id":"node/pve","maxdisk":72722055168,"type":"node"}
    """#

    private func snapshot(_ resources: String...) async throws -> ClusterSnapshot {
        try await StubServer("GET /cluster/resources", .data("[\(resources.joined(separator: ","))]")).client.snapshot()
    }

    private func machine(_ resource: String) async throws -> Machine {
        try #require(try await snapshot(resource).machines.first)
    }

    @Test func `a running container`() async throws {
        #expect(try await machine(Self.container) == Machine(
            id: 109, node: "pve", kind: .container, name: "web",
            state: .running(Machine.Load(
                processor: 0.049, memory: 1_293_647_872, memoryOnHost: 1_293_647_872, disk: 8_239_325_184,
                uptime: .seconds(2_593_003), received: 8_762_515_810, sent: 259_724_587
            )),
            limits: Machine.Limits(cores: 2, memory: 4_294_967_296, disk: 33_636_024_320),
            tags: ["a", "b"], lock: nil
        ))
    }

    @Test func `a virtual machine on version 9 does not report its disk, but reports its memory on the host`() async throws {
        let load = try #require(try await machine(#"""
        {"type":"qemu","vmid":110,"name":"lab","status":"running","node":"pve","template":0,"maxcpu":4,"cpu":1.02,"maxmem":"10240","mem":"2048",
         "memhost":3072.4,"maxdisk":34359738368,"disk":0,"uptime":"60","netin":1,"netout":2,"lock":"backup"}
        """#).load)
        #expect(load.disk == nil)
        #expect(load.memory == 2048)
        #expect(load.memoryOnHost == 3072)
        #expect(load.uptime == .seconds(60))
        #expect(load.processor == 1)
    }

    @Test func `limits can be typed as text, and a lock is kept`() async throws {
        let machine = try await machine(#"""
        {"type":"lxc","vmid":"111","name":"small","status":"stopped","node":"pve","template":"0","maxcpu":0.5,"cpu":0,"maxmem":"10240",
         "mem":0,"maxdisk":1,"disk":0,"uptime":0,"netin":0,"netout":0,"lock":"backup"}
        """#)
        #expect(machine.id == 111)
        #expect(machine.state == .stopped)
        #expect(machine.load == nil)
        #expect(machine.limits == Machine.Limits(cores: 0.5, memory: 10_240, disk: 1))
        #expect(machine.lock == "backup")
        #expect(machine.tags.isEmpty)
    }

    @Test func `a template`() async throws {
        let machine = try await machine(#"{"type":"qemu","vmid":9000,"name":"base","status":"stopped","node":"pve","template":1,"maxcpu":2}"#)
        #expect(machine.state == .template)
    }

    @Test(arguments: ["running", "paused", "io-error", "prelaunch"])
    func `a machine whose process exists still holds its memory, and only a paused one is paused`(status: String) async throws {
        let machine = try await machine(#"""
        {"type":"qemu","vmid":110,"name":"lab","status":"\#(status)","node":"pve","maxcpu":4,"cpu":0,"maxmem":4,"mem":3,"maxdisk":1,"uptime":60,"netin":0,"netout":0}
        """#)
        let load = try #require(machine.load)
        #expect(load.memory == 3)
        #expect(machine.state == (status == "paused" ? .paused(load) : .running(load)))
    }

    @Test func `a machine Proxmox knows only by its number`() async throws {
        let snapshot = try await snapshot(
            #"{"type":"qemu","vmid":110,"id":"qemu/110","node":"pve","status":"unknown"}"#,
            #"{"type":"lxc","vmid":109,"id":"lxc/109","node":"pve","status":"unknown"}"#
        )
        #expect(snapshot.machines.map(\.name) == ["CT 109", "VM 110"])
        #expect(snapshot.machines.allSatisfy { $0.state == .unknown })
        #expect(snapshot.machines.allSatisfy { $0.limits == Machine.Limits(cores: 0, memory: 0, disk: 0) })
    }

    @Test func `nodes, whether they answer or not`() async throws {
        let snapshot = try await snapshot(
            Self.onlineNode,
            #"{"type":"node","node":"pve10","id":"node/pve10","status":"offline","level":""}"#,
            #"{"type":"node","node":"pve2","id":"node/pve2","status":"unknown"}"#
        )
        #expect(snapshot.nodes == [
            Node(id: "pve", state: .online(Node.Load(
                processor: 0.0355, cores: 12, memory: Usage(used: 12_655_366_144, total: 16_537_034_752),
                systemDisk: Usage(used: 34_377_404_416, total: 72_722_055_168), uptime: .seconds(2_593_063)
            ))),
            Node(id: "pve2", state: .offline),
            Node(id: "pve10", state: .offline),
        ])
    }

    /// What an account without the Sys.Audit privilege receives.
    @Test func `a node that hides its figures is still online`() async throws {
        let node = try #require(try await snapshot(#"{"type":"node","node":"pve","id":"node/pve","status":"online","level":""}"#).nodes.first)
        guard case .online(let load) = node.state else {
            Issue.record("expected the node to be online")
            return
        }
        #expect(load.cores == 0)
        #expect(load.memory.fraction == 0)
    }

    @Test func `storages, with shared ones listed once`() async throws {
        func storage(_ name: String, on node: String, isShared: Int, isMounted: Bool) -> String {
            let usage = isMounted ? #""status":"available","maxdisk":100,"disk":40"# : #""status":"unknown""#
            return #"{"type":"storage","id":"storage/\#(node)/\#(name)","storage":"\#(name)","node":"\#(node)","shared":\#(isShared),"plugintype":"dir","content":"backup,iso,zfs-send",\#(usage)}"#
        }
        let snapshot = try await snapshot(
            storage("nas", on: "a", isShared: 1, isMounted: false),
            storage("nas", on: "c", isShared: 1, isMounted: true),
            storage("nas", on: "b", isShared: 1, isMounted: true),
            storage("local", on: "b", isShared: 0, isMounted: true),
            storage("local", on: "a", isShared: 0, isMounted: false)
        )
        let accepts: Set<Volume.Kind> = [.backup, .installer, .other("zfs-send")]
        #expect(snapshot.storages == [
            Storage(id: "a/local", name: "local", node: "a", isShared: false, usage: nil, accepts: accepts),
            Storage(id: "b/local", name: "local", node: "b", isShared: false, usage: Usage(used: 40, total: 100), accepts: accepts),
            Storage(id: "nas", name: "nas", node: "b", isShared: true, usage: Usage(used: 40, total: 100), accepts: accepts),
        ])
    }

    @Test func `entries of unknown types are ignored, even malformed ones`() async throws {
        let snapshot = try await snapshot(
            #"{"id":"sdn/pve/localnetwork","sdn":"localnetwork","status":"ok","type":"sdn","node":"pve"}"#,
            #"{"type":"pool","vmid":"nonsense"}"#, #"{"no":"type"}"#, "null", "3",
            Self.container
        )
        #expect(snapshot.machines.map(\.id) == [109])
        #expect(snapshot.nodes.isEmpty)
        #expect(snapshot.storages.isEmpty)
    }

    @Test func `a malformed machine or node is reported with its place`() async throws {
        await #expect(throws: ProxmoxError.unexpectedResponse("/cluster/resources[1].vmid: missing")) {
            try await snapshot(Self.onlineNode, #"{"type":"lxc","name":"web","node":"pve","status":"running"}"#)
        }
        await #expect(throws: ProxmoxError.unexpectedResponse(#"/cluster/resources[0].maxmem: expected a whole number, found "lots""#)) {
            try await snapshot(#"{"type":"node","node":"pve","status":"online","cpu":0,"maxcpu":1,"mem":1,"maxmem":"lots"}"#)
        }
        await #expect(throws: ProxmoxError.unexpectedResponse("/cluster/resources[0].mem: missing")) {
            try await snapshot(#"{"type":"node","node":"pve","status":"online","cpu":0,"maxcpu":1}"#)
        }
        await #expect(throws: ProxmoxError.unexpectedResponse("/cluster/resources: expected a list, found an object")) {
            try await StubServer("GET /cluster/resources", .data("{}")).client.snapshot()
        }
    }
}
