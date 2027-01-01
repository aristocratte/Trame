import Foundation
import ProxmoxKit
import Testing
@testable import Trame

struct AttentionTests {
    private let now = Date(timeIntervalSince1970: 1_798_650_000)

    private func snapshot(_ machines: [Machine] = [], storages: [Storage] = [], memory: Int64 = 16 << 30) -> ClusterSnapshot {
        let load = Node.Load(processor: 0, cores: 12, memory: Usage(used: 1, total: memory), systemDisk: Usage(used: 1, total: 2), uptime: .seconds(1))
        return ClusterSnapshot(nodes: [Node(id: "pve", state: .online(load))], machines: machines, storages: storages)
    }

    private func machine(_ id: Int, _ name: String, memory: Int64 = 1 << 30, isOn: Bool = true) -> Machine {
        let load = Machine.Load(processor: 0, memory: 1, memoryOnHost: 1, disk: nil, uptime: .seconds(1), received: 0, sent: 0)
        return Machine(id: id, node: "pve", kind: .container, name: name, state: isOn ? .running(load) : .stopped, limits: .init(cores: 1, memory: memory, disk: 1), tags: [], lock: nil)
    }

    private func task(_ kind: String, about subject: String, ago seconds: Double, failing reason: String? = nil) throws -> TaskRecord {
        let start = now.addingTimeInterval(-seconds)
        let id = try TaskID(parsing: "UPID:pve:0000ABCD:00000001:\(String(Int(start.timeIntervalSince1970), radix: 16, uppercase: true)):\(kind):\(subject):root@pam:")
        return TaskRecord(id: id, kind: kind, subject: subject, user: "root@pam", startedAt: start, state: .ended(at: start, reason.map(TaskOutcome.failed) ?? .succeeded))
    }

    @Test func `nothing is said of a server that is well`() throws {
        let done = try task("vzdump", about: "100", ago: 60)
        #expect(Attention.all(in: snapshot([machine(100, "web")]), tasks: [done], unplanned: [], now: now).isEmpty)
        // Nobody knows yet: that is no reason to worry anybody.
        #expect(Attention.all(in: snapshot([machine(100, "web")]), tasks: [], unplanned: nil, now: now).isEmpty)
    }

    @Test func `machines without a scheduled backup are named together`() {
        let machines = [machine(100, "web"), machine(110, "home-lab"), machine(111, "sauvée")]
        let points = Attention.all(in: snapshot(machines), tasks: [], unplanned: [100, 110], now: now)
        #expect(points.map(\.title) == ["2 machines n’ont pas de sauvegarde planifiée"])
        #expect(points.first?.detail == "web, home-lab")
        #expect(points.first?.place == .host(.backups))
        #expect(Attention.all(in: snapshot(machines), tasks: [], unplanned: [110], now: now).first?.title == "home-lab n’a pas de sauvegarde planifiée")
    }

    @Test func `a failure counts for a day, unless it has gone well since`() throws {
        let failed = try task("vzdump", about: "100", ago: 3600, failing: "job errors")
        #expect(Attention.all(in: snapshot([machine(100, "web")]), tasks: [failed], unplanned: [], now: now).map(\.title) == ["Sauvegarde\u{00A0}: web a échoué"])
        #expect(Attention.all(in: snapshot(), tasks: [failed, try task("vzdump", about: "100", ago: 60)], unplanned: [], now: now).isEmpty)
        #expect(Attention.all(in: snapshot(), tasks: [try task("vzdump", about: "100", ago: 90_000, failing: "job errors")], unplanned: [], now: now).isEmpty)
        // Closing its window ends a console that way.
        #expect(Attention.all(in: snapshot(), tasks: [try task("vncproxy", about: "100", ago: 60, failing: "connection timed out")], unplanned: [], now: now).isEmpty)
    }

    @Test func `memory is only worth a word when much more is promised than there is`() {
        let slightly = [machine(100, "web", memory: 7 << 30), machine(110, "home-lab", memory: 10 << 30)]
        #expect(Attention.all(in: snapshot(slightly), tasks: [], unplanned: [], now: now).isEmpty)
        let much = slightly + [machine(111, "jeu", memory: 8 << 30)]
        let point = Attention.all(in: snapshot(much), tasks: [], unplanned: [], now: now).first
        #expect(point?.place == .machine(110))
        #expect(point?.tab == .hardware)
        // One that is off has been given nothing.
        #expect(Attention.all(in: snapshot(slightly + [machine(111, "jeu", memory: 8 << 30, isOn: false)]), tasks: [], unplanned: [], now: now).isEmpty)
    }

    @Test func `a storage that is nearly full comes first`() {
        let storage = Storage(id: "pve/local", name: "local", node: "pve", isShared: false, usage: Usage(used: 92, total: 100), accepts: [.backup])
        let points = Attention.all(in: snapshot([machine(100, "web")], storages: [storage]), tasks: [], unplanned: [100], now: now)
        #expect(points.map(\.subject) == [.fullStorage("pve/local"), .noBackupJob])
    }
}

struct HostCommandTests {
    private let node = Node(id: "aris", state: .online(.init(processor: 0, cores: 1, memory: Usage(used: 0, total: 1), systemDisk: Usage(used: 0, total: 1), uptime: .seconds(1))))

    @Test func `each command says which machines it touches`() {
        let machines = [Machine.sample(id: 100, name: "web"), .sample(id: 110, name: "home-lab", load: nil)]
        #expect(HostCommand.startMachines.question(about: node, with: machines).consequence == "home-lab")
        #expect(HostCommand.shutDownMachines.concerned(among: machines).map(\.name) == ["web"])
        #expect(HostCommand.restart.question(about: node, with: machines).consequence.hasPrefix("web\u{00A0}: ces machines s’éteignent d’abord."))
        #expect(HostCommand.startMachines.obstacle(on: node, with: [machines[0]]) == "Elles sont toutes allumées")
        #expect(HostCommand.restart.obstacle(on: Node(id: "aris", state: .offline), with: machines) == "Le serveur ne répond pas")
    }
}
