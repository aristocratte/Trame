import ProxmoxKit
import Testing
@testable import Trame

/// What Proxmox lists in the minute after a host was switched on, as it was read on a real one.
struct StartingHostTests {
    private let named = Machine.sample(id: 109, name: "web")
    private let numbered = Machine(id: 109, node: "pve", kind: .container, name: "CT 109", state: .unknown, limits: .init(cores: 0, memory: 0, disk: 0), tags: [], lock: nil)

    private func snapshot(_ machine: Machine, sized: Bool = false, up: Duration = .seconds(19)) -> ClusterSnapshot {
        let load = Node.Load(processor: 0, cores: 12, memory: Usage(used: 1, total: 2), systemDisk: Usage(used: 1, total: 2), uptime: up)
        let local = Storage(id: "pve/local", name: "local", node: "pve", isShared: false, usage: sized ? Usage(used: 1, total: 2) : nil, accepts: [.backup])
        return ClusterSnapshot(nodes: [Node(id: "pve", state: .online(load))], machines: [machine], storages: [local])
    }

    @Test func `a host is starting until something of it is known`() {
        #expect(snapshot(numbered).isStarting("pve"))
        #expect(!snapshot(numbered, sized: true).isStarting("pve"))
        #expect(!snapshot(named).isStarting("pve"))
        #expect(!snapshot(numbered, up: .seconds(9000)).isStarting("pve"))
        #expect(!snapshot(numbered).isStarting("elsewhere"))
    }

    @Test func `a storage without a size is only missing once the host has started`() async {
        let (starting, running) = (ServerSession(name: "a", link: ScriptedLink(listing: snapshot(numbered))), ServerSession(name: "b", link: ScriptedLink(listing: snapshot(named))))
        await starting.refresh()
        await running.refresh()
        #expect(starting.silence(of: snapshot(numbered).storages[0]).text == "En attente")
        #expect(running.silence(of: snapshot(named).storages[0]).text == "Absent")
    }

    @Test func `a storage that has just been added is awaited, not missing`() async {
        let link = ScriptedLink(listing: ClusterSnapshot(nodes: snapshot(named).nodes, machines: [named], storages: []))
        let session = ServerSession(name: "aris", link: link)
        await session.refresh()
        await link.list(snapshot(named))
        await session.refresh()
        #expect(session.silence(of: snapshot(named).storages[0]).text == "En attente")
    }

    @Test func `a machine keeps its name while Proxmox only gives its number`() {
        let kept = snapshot(numbered).recalling(snapshot(named)).machines[0]
        #expect(kept.name == "web")
        #expect(kept.limits == named.limits)
        #expect(kept.state == .unknown)
        #expect(snapshot(numbered).recalling(nil).machines == [numbered])
        #expect(snapshot(named).recalling(snapshot(numbered)).machines == [named])
    }

    @Test func `a machine that has just been made says its name before Proxmox has looked at it`() async {
        let link = ScriptedLink(configurations: [109: Configuration(["hostname": "essai", "memory": "256", "cores": "1", "tags": "lab"])], listing: snapshot(numbered))
        let session = ServerSession(name: "aris", link: link)
        await session.refresh()
        let machine = session.snapshot?.machines.first
        #expect(machine?.name == "essai")
        #expect(machine?.limits.memory == 256 << 20)
        #expect(machine?.tags == ["lab"])
        #expect(machine?.state == .unknown)
    }

    @Test func `one that is still being written keeps its number`() async {
        let session = ServerSession(name: "aris", link: ScriptedLink(configurations: [109: Configuration(["lock": "create"])], listing: snapshot(numbered)))
        await session.refresh()
        #expect(session.snapshot?.machines == [numbered])
    }

    @Test func `the same number given to a machine of another kind is another machine`() {
        let other = Machine(id: 109, node: "pve", kind: .virtualMachine, name: "VM 109", state: .unknown, limits: numbered.limits, tags: [], lock: "create")
        #expect(snapshot(other).recalling(snapshot(named)).machines == [other])
    }
}
