import Testing
@testable import ProxmoxKit

struct TaskIDTests {
    @Test(arguments: [
        "UPID:aris:0029A489:0F29D5D6:6B308956:vzstart:109:root@pam:",
        "UPID:aris:0029A489:10F29D5D6:6B308956:aptupdate::root@pam:",
        "UPID:aris:0029A489:0F29D5D6:6B308956:qmstart:110:root@pam!trame:",
    ])
    func `knows the node that runs the job`(upid: String) throws {
        let task = try TaskID(parsing: upid)
        #expect(task.rawValue == upid)
        #expect(task.node == "aris")
    }

    @Test(arguments: ["", "OK", "UPID:aris:0029A489", "UPID::0029A489:0F29D5D6:6B308956:vzstart:109:root@pam:", "UPID:a/b c:1:2:3:t::u:"])
    func `refuses anything else`(text: String) {
        #expect(throws: ProxmoxError.self) { try TaskID(parsing: text) }
    }
}
