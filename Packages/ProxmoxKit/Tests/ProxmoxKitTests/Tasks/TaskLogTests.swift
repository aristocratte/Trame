import Testing
@testable import ProxmoxKit

struct TaskLogTests {
    @Test(arguments: [
        (#"[{"n":1,"t":"purging CT 101 from related configurations.."},{"n":2,"t":""},{"n":3,"t":"TASK OK"}]"#, ["purging CT 101 from related configurations..", "", "TASK OK"]),
        (#"[{"n":1,"t":"no content"}]"#, []),
        ("[]", []),
    ])
    func `the lines a job wrote`(data: String, lines: [String]) async throws {
        let upid = "UPID:pve:003EE4ED:0A973241:6B24D480:vzdestroy:101:root@pam:"
        let server = try StubServer("GET /nodes/pve/tasks/\(upid)/log", .data(data))
        #expect(try await server.client.log(of: TaskID(parsing: upid)) == lines)
        #expect(server.requests.first?.query == "limit=5000")
    }
}
