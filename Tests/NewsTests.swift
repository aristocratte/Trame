import Foundation
import ProxmoxKit
import Testing
@testable import Trame

struct NewsTests {
    private let start = Date(timeIntervalSince1970: 1_798_650_000)

    private func report(_ machines: [Machine], _ tasks: [TaskRecord] = [], silence: TimeInterval? = nil, up: Duration = .seconds(9000)) -> Report {
        let load = Node.Load(processor: 0, cores: 12, memory: Usage(used: 0, total: 1), systemDisk: Usage(used: 0, total: 1), uptime: up)
        return Report(server: "aris", name: "aris", nodes: [Node(id: "pve", state: .online(load))], machines: machines, tasks: tasks, silence: silence)
    }

    private func task(_ kind: String, about subject: String = "109", _ state: TaskRecord.State) throws -> TaskRecord {
        TaskRecord(id: try TaskID(parsing: "UPID:pve:0000ABCD:00000001:6B308956:\(kind):\(subject):root@pam:"), kind: kind, subject: subject, user: "root@pam", startedAt: start, state: state)
    }

    private let on = Machine.sample(id: 109, name: "web"), off = Machine.sample(id: 109, name: "web", load: nil)

    @Test func `a long task that ends is told, a short one is not`() throws {
        let before = report([on], [try task("vzdump", .running)])
        let long = News.between(before, report([on], [try task("vzdump", .ended(at: start + 40, .succeeded))]))
        #expect(long.map(\.title) == ["Sauvegarde\u{00A0}: terminé"])
        #expect(long.first?.place == Place(server: "aris", subject: .machine(109)))
        #expect(News.between(before, report([on], [try task("vzdump", .ended(at: start + 4, .succeeded))])).isEmpty)
    }

    @Test func `a failure is told however short, once`() throws {
        let after = report([on], [try task("vzdump", .ended(at: start + 2, .failed("job errors")))])
        #expect(News.between(report([on], [try task("vzdump", .running)]), after).map(\.kind) == [.failure])
        #expect(News.between(after, after).isEmpty)
    }

    @Test func `closing a console is no news`() throws {
        #expect(News.between(report([on], [try task("vncproxy", .running)]), report([on], [try task("vncproxy", .ended(at: start + 60, .failed("timeout")))])).isEmpty)
    }

    @Test func `a machine that stops is only told when nobody asked for it`() throws {
        #expect(News.between(report([on]), report([off])).map(\.title) == ["web s’est arrêtée"])
        #expect(News.between(report([on]), report([off], [try task("vzshutdown", .ended(at: start, .succeeded))])).isEmpty)
        #expect(News.between(report([on]), report([off], [try task("stopall", about: "", .running)])).isEmpty)
        #expect(News.between(report([off]), report([off])).isEmpty)
    }

    @Test func `the machines of a host that starts again are not told one by one`() {
        #expect(News.between(report([on], up: .seconds(9000)), report([off], up: .seconds(40))).isEmpty)
        #expect(News.between(report([on], up: .seconds(9000)), report([off], up: .seconds(9003))).count == 1)
    }

    @Test func `a server is only missed after a minute, and its return is told`() {
        #expect(News.between(report([on]), report([on], silence: 20)).isEmpty)
        #expect(News.between(report([on], silence: 58), report([on], silence: 61)).map(\.title) == ["aris ne répond plus"])
        #expect(News.between(report([on], silence: 61), report([on], silence: 64)).isEmpty)
        #expect(News.between(report([on], silence: 64), report([on])).map(\.title) == ["aris répond de nouveau"])
    }
}
