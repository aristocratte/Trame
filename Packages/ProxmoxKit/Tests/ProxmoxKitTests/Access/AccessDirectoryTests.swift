import Testing
@testable import ProxmoxKit

struct AccessDirectoryTests {
    @Test func `who a role can be given to, and what each role allows`() async throws {
        let server = try StubServer([
            "GET /access/users": [.data(#"""
            [{"userid":"zoe@ldap","enable":1},
             {"userid":"root@pam","enable":1,"expire":0,"realm-type":"pam","email":"root@example.com","tokens":[{"tokenid":"trame","privsep":0,"expire":0},{"tokenid":"ci","privsep":"1"}]},
             {"userid":"jean@pve","enable":1,"expire":0,"groups":"web,admins","tokens":[]}]
            """#)],
            "GET /access/groups": [.data(#"[{"groupid":"web","users":"jean@pve","comment":"Site"},{"groupid":"admins","users":"jean@pve"}]"#)],
            "GET /access/roles": [.data(#"""
            [{"roleid":"PVEVMUser","privs":"VM.Console,VM.Audit,VM.PowerMgmt","special":1},{"roleid":"NoAccess","privs":"","special":1},{"roleid":"lab","privs":"VM.Audit"}]
            """#)],
        ])
        #expect(try await server.client.accessDirectory() == AccessDirectory(
            holders: [.user("root@pam"), .token("root@pam!ci"), .token("root@pam!trame"), .user("jean@pve"), .user("zoe@ldap"), .group("admins"), .group("web")],
            roles: [
                AccessRole(name: "lab", privileges: ["VM.Audit"]), AccessRole(name: "NoAccess", privileges: [], isBuiltIn: true),
                AccessRole(name: "PVEVMUser", privileges: ["VM.Audit", "VM.Console", "VM.PowerMgmt"], isBuiltIn: true),
            ],
            unrestrictedTokens: [.token("root@pam!trame")]
        ))
        // Proxmox leaves disabled accounts out by itself, and only adds tokens when asked.
        #expect(server.requests.first?.query == "enabled=1&full=1")
    }
}
