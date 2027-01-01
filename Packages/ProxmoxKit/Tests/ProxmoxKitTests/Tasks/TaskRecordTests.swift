import Foundation
import Testing
@testable import ProxmoxKit

struct TaskRecordTests {
    @Test func `the activity log, newest first`() async throws {
        let server = try StubServer("GET /cluster/tasks", .data(#"""
        [{"user":"root@pam","upid":"UPID:pve:003EE4ED:0A973241:6B24D480:vzdestroy:101:root@pam:","status":"OK","starttime":1797575808,
          "endtime":1797575809,"id":"101","type":"vzdestroy","node":"pve","saved":"1"},
         {"user":"root@pam","tokenid":"trame","upid":"UPID:pve2:0029A489:0F29D5D6:6B308956:vzdump::root@pam!trame:","starttime":"1798342998",
          "id":"","type":"vzdump","node":"pve2","pid":2729097},
         {"user":"jean@pve","upid":"UPID:pve:0029A488:0F29D5D6:6B308000:qmstart:110:jean@pve:","status":"start failed: no space left",
          "starttime":1798340608,"endtime":1798340610,"id":"110","type":"qmstart","node":"pve","saved":"1"}]
        """#))
        #expect(try await server.client.recentTasks() == [
            TaskRecord(
                id: try TaskID(parsing: "UPID:pve2:0029A489:0F29D5D6:6B308956:vzdump::root@pam!trame:"),
                kind: "vzdump", subject: nil, user: "root@pam", startedAt: Date(timeIntervalSince1970: 1_798_342_998), state: .running
            ),
            TaskRecord(
                id: try TaskID(parsing: "UPID:pve:0029A488:0F29D5D6:6B308000:qmstart:110:jean@pve:"),
                kind: "qmstart", subject: "110", user: "jean@pve", startedAt: Date(timeIntervalSince1970: 1_798_340_608),
                state: .ended(at: Date(timeIntervalSince1970: 1_798_340_610), .failed("start failed: no space left"))
            ),
            TaskRecord(
                id: try TaskID(parsing: "UPID:pve:003EE4ED:0A973241:6B24D480:vzdestroy:101:root@pam:"),
                kind: "vzdestroy", subject: "101", user: "root@pam", startedAt: Date(timeIntervalSince1970: 1_797_575_808),
                state: .ended(at: Date(timeIntervalSince1970: 1_797_575_809), .succeeded)
            ),
        ])
    }

    @Test func `what was done to one machine, and what is being done to it`() async throws {
        let server = try StubServer("GET /nodes/pve/tasks", .data(#"""
        [{"upid":"UPID:pve:0029A489:0F29D5D6:6B308956:vzdump:109:root@pam!trame:","type":"vzdump","id":"109","user":"root@pam","tokenid":"trame",
          "starttime":1798342998,"status":"RUNNING","node":"pve","pid":2729097,"pstart":254400982},
         {"upid":"UPID:pve:00000770:000006A9:6B09B7E7:vzstart:109:root@pam:","type":"vzstart","id":"109","user":"root@pam","starttime":1795799015,
          "endtime":1795799060,"status":"OK","node":"pve","pid":1904,"pstart":1705},
         {"upid":"UPID:pve:0029A500:0F29D5E0:6B308960:vzsnapshot:109:root@pam:","type":"vzsnapshot","id":"109","user":"root@pam","starttime":1798343008,
          "endtime":1798343009,"status":"snapshot feature is not available","node":"pve","pid":2729216,"pstart":254400992}]
        """#))
        let tasks = try await server.client.tasks(of: .sample(.container))
        #expect(tasks.map(\.kind) == ["vzsnapshot", "vzdump", "vzstart"])
        #expect(tasks.map(\.state) == [
            .ended(at: Date(timeIntervalSince1970: 1_798_343_009), .failed("snapshot feature is not available")), .running,
            .ended(at: Date(timeIntervalSince1970: 1_795_799_060), .succeeded),
        ])
        #expect(server.requests.first?.query == "vmid=109&source=all&limit=1000")
    }

    @Test func `jobs started in the same second keep their order`() async throws {
        func entry(_ process: String) -> String {
            #"{"user":"root@pam","upid":"UPID:pve:\#(process):0F29D5D6:6B308956:vzstart:109:root@pam:","starttime":1798342998,"id":"109","type":"vzstart","node":"pve"}"#
        }
        let server = try StubServer(["GET /cluster/tasks": [
            .data("[\(entry("00000001")),\(entry("00000002"))]"),
            .data("[\(entry("00000002")),\(entry("00000001"))]"),
        ]])
        let client = server.client
        #expect(try await client.recentTasks() == client.recentTasks())
    }
}
