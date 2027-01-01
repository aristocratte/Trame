import Testing
@testable import ProxmoxKit

struct AccessGrantTests {
    private static let auditor = StubServer.Reply.data(#"{"/access":{"Sys.Audit":1},"/":{"Sys.Audit":1}}"#)
    private static let machines = StubServer.Reply.data(#"[{"type":"qemu","vmid":110,"pool":"other","node":"pve"},{"type":"lxc","vmid":"109","pool":"lab/web","node":"pve"}]"#)

    private static func entry(_ path: String, _ type: String, _ name: String, _ role: String, reachesBelow: Bool = true) -> String {
        #"{"path":"\#(path)","type":"\#(type)","ugid":"\#(name)","roleid":"\#(role)","propagate":\#(reachesBelow ? 1 : 0)}"#
    }

    private func grants(_ entries: [String], machines: StubServer.Reply = machines) async throws -> [AccessGrant] {
        try await StubServer([
            "GET /access/permissions": [Self.auditor], "GET /access/acl": [.data("[\(entries.joined(separator: ","))]")], "GET /cluster/resources": [machines],
        ]).client.grants(on: .sample(.container))
    }

    @Test func `the machine's own, then those it gets from its place and from its pool`() async throws {
        let entries = [
            Self.entry("/", "group", "admins", "Administrator"), Self.entry("/pool/lab", "token", "root@pam!ci", "PVEVMUser"),
            Self.entry("/vms", "user", "zoe@pve", "PVEAuditor"), Self.entry("/vms/109", "user", "jean@pve", "PVEVMUser", reachesBelow: false),
            Self.entry("/vms/109", "user", "jean@pve", "PVEVMAdmin"), Self.entry("/pool/lab/web", "group", "web", "PVEVMAdmin", reachesBelow: false),
            // None of these reaches it.
            Self.entry("/vms", "user", "paul@pve", "PVEVMAdmin", reachesBelow: false), Self.entry("/", "user", "paul@pve", "PVEAdmin", reachesBelow: false),
            Self.entry("/pool/lab", "user", "paul@pve", "PVEVMAdmin", reachesBelow: false), Self.entry("/vms/110", "user", "paul@pve", "PVEVMAdmin"),
            Self.entry("/pool/other", "user", "paul@pve", "PVEVMAdmin"), Self.entry("/storage/local", "user", "paul@pve", "PVEDatastoreUser"),
        ]
        let grants = try await grants(entries)
        #expect(grants == [
            AccessGrant(path: "/vms/109", holder: .user("jean@pve"), role: "PVEVMAdmin", reachesBelow: true),
            AccessGrant(path: "/vms/109", holder: .user("jean@pve"), role: "PVEVMUser", reachesBelow: false),
            AccessGrant(path: "/vms", holder: .user("zoe@pve"), role: "PVEAuditor", reachesBelow: true),
            AccessGrant(path: "/", holder: .group("admins"), role: "Administrator", reachesBelow: true),
            AccessGrant(path: "/pool/lab/web", holder: .group("web"), role: "PVEVMAdmin", reachesBelow: false),
            AccessGrant(path: "/pool/lab", holder: .token("root@pam!ci"), role: "PVEVMUser", reachesBelow: true),
        ])
        #expect(grants.map { $0.isOwn(to: .sample(.container)) } == [true, true, false, false, false, false])
    }

    @Test func `a pool counts for its own machines only`() async throws {
        let entries = [Self.entry("/pool/lab/web", "user", "jean@pve", "PVEVMUser"), Self.entry("/pool", "user", "zoe@pve", "PVEAuditor")]
        #expect(try await grants(entries, machines: .data(#"[{"type":"lxc","vmid":109,"node":"pve"}]"#)).isEmpty)
    }

    /// That is how Proxmox decides: a role given on the machine can take rights away.
    @Test func `what a holder has nearer replaces what it has further up`() async throws {
        let entries = [
            Self.entry("/", "user", "jean@pve", "Administrator"), Self.entry("/vms", "user", "jean@pve", "PVEVMAdmin"), Self.entry("/vms/109", "user", "jean@pve", "NoAccess"),
            Self.entry("/vms", "group", "jean@pve", "PVEAuditor"),
        ]
        #expect(try await grants(entries, machines: .data("[]")).map(\.role) == ["NoAccess", "PVEAuditor"])
    }

    /// Proxmox would answer with a list that looks empty.
    @Test(arguments: ["{}", #"{"/vms/109":{"VM.Allocate":1}}"#, #"{"/":{"Permissions.Modify":0}}"#])
    func `an account that may not see them is told so`(rights: String) async throws {
        let server = try StubServer("GET /access/permissions", .data(rights))
        await #expect(throws: ProxmoxError.forbidden("Permission check failed (/access, Sys.Audit)")) {
            try await server.client.grants(on: .sample(.container))
        }
        #expect(server.requests.count == 1)
    }

    @Test func `whoever changes all permissions sees them all`() async throws {
        let server = try StubServer([
            "GET /access/permissions": [.data(#"{"/":{"Permissions.Modify":1}}"#)], "GET /access/acl": [.data("[]")], "GET /cluster/resources": [.data("[]")],
        ])
        #expect(try await server.client.grants(on: .sample(.container)).isEmpty)
    }

    @Test(arguments: [(AccessHolder.user("jean@pve"), "users=jean%40pve"), (.group("web"), "groups=web"), (.token("root@pam!ci"), "tokens=root%40pam%21ci")])
    func `giving a role, and taking it back`(holder: AccessHolder, named: String) async throws {
        let server = try StubServer("PUT /access/acl", .data("null"))
        try await server.client.give("PVEVMUser", to: holder, on: .sample(.virtualMachine))
        try await server.client.revoke(AccessGrant(path: "/pool/lab", holder: holder, role: "PVEVMUser", reachesBelow: true))
        #expect(server.requests.map(\.body) == ["path=%2Fvms%2F109&roles=PVEVMUser&\(named)", "path=%2Fpool%2Flab&roles=PVEVMUser&\(named)&delete=1"])
    }
}
