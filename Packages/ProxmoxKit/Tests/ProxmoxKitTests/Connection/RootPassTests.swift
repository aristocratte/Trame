import Testing
@testable import ProxmoxKit

struct RootPassTests {
    private static let call = "PUT /nodes/pve/lxc/109/config"
    private static let refusal = StubServer.Reply.refusal(status: 403, message: #"Permission check failed (changing the hookscript is only allowed for root@pam)\n"#)
    private static let root = SignIn.Session(user: UserID(name: "root", realm: "pam"), ticket: "PVE:root@pam:TICKET", csrfToken: "CSRF")

    private func change(on client: ProxmoxClient) async throws {
        _ = try await client.apply(ConfigurationChange(from: Configuration(), to: Configuration(["hookscript": "local:snippets/a.sh"])), to: .sample(.container), digest: "d")
    }

    @Test func `what is kept for root is asked again as root, once and unchanged`() async throws {
        let server = try StubServer([Self.call: [Self.refusal, .data("null")]])
        try await change(on: server.client { refusal in
            #expect(refusal.contains("changing the hookscript"))
            return Self.root
        })
        #expect(server.requests.count == 2)
        #expect(server.requests[0].body == server.requests[1].body)
        #expect(server.requests[0].headers["Authorization"] != nil)
        #expect(server.requests[1].headers["Authorization"] == nil)
        #expect(server.requests[1].headers["Cookie"]?.contains("PVEAuthCookie=") == true)
        #expect(server.requests[1].headers["CSRFPreventionToken"] == "CSRF")
    }

    @Test func `the refusal stands when nobody lets root in`() async throws {
        let server = try StubServer(Self.call, Self.refusal)
        await #expect(throws: ProxmoxError.rootOnly("Permission check failed (changing the hookscript is only allowed for root@pam)")) {
            try await change(on: server.client { _ in nil })
        }
        #expect(server.requests.count == 1)
    }

    @Test func `another refusal never wakes root`() async throws {
        let server = try StubServer(Self.call, .refusal(status: 403, message: "Permission check failed (/vms/109, VM.Config.Options)"))
        await #expect(throws: ProxmoxError.forbidden("Permission check failed (/vms/109, VM.Config.Options)")) {
            try await change(on: server.client { _ in
                Issue.record("root was asked for")
                return Self.root
            })
        }
    }

    @Test(arguments: [
        "only root can set 'affinity' config", "only root can set 'usb0' config for real devices", "only root@pam can set 'romfile' option",
        "Only root can pass arbitrary filesystem paths.", "mount point type bind is only allowed for root@pam",
        "configuring device passthrough is only allowed for root@pam", "changing feature flags (except nesting) is only allowed for root@pam",
        "Permission check failed (user != root@pam)", "Only root may use this option.",
    ])
    func `is known by its words, whatever the status`(message: String) async throws {
        for status in [400, 403, 500] {
            let server = try StubServer("GET /cluster/resources", .refusal(status: status, message: message))
            await #expect(throws: ProxmoxError.rootOnly(message)) { try await server.client.snapshot() }
        }
    }
}
