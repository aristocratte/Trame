import Foundation
import Testing
@testable import ProxmoxKit

/// The calls that carry little more than a name: where each one goes, and with what.
struct PlainCallsTests {
    struct Call: Sendable, CustomTestStringConvertible {
        let line: String
        let sent: String
        let send: @Sendable (ProxmoxClient) async throws -> Void

        init(_ line: String, _ sent: String = "", _ send: @escaping @Sendable (ProxmoxClient) async throws -> Void) { (self.line, self.sent, self.send) = (line, sent, send) }

        var testDescription: String { line }
    }

    private static let camille = UserID(name: "camille", realm: "pve")
    private static let codes = SecondFactor(id: "totp:3f2a", kind: .codes)
    private static let local = Storage(id: "pve/local", name: "local", node: "pve", isShared: false, usage: nil, accepts: [.backup])
    private static let metrics = MetricServer("maison", server: "influx.example.com", port: 8086, kind: .influx(.init()))
    private static let phone = NotificationTarget("telephone", .webhook(Webhook()))

    private static let calls: [Call] = [
        Call("DELETE /access/domains/maison") { try await $0.remove(RealmDefinition("maison", .openid)) },
        Call("POST /pools", "comment=Essais&poolid=lab") { client in
            var pool = ResourcePool("lab")
            pool.comment = "Essais"
            try await client.add(pool)
        },
        Call("PUT /access/tfa/camille@pve/totp:3f2a", "enable=0") { try await $0.turn(codes, on: false, of: camille) },
        Call("DELETE /cluster/backup/backup-1") { try await $0.remove(BackupJob(id: "backup-1", options: [:])) },
        Call("PUT /nodes/pve/disks/wipedisk", "disk=%2Fdev%2Fsdb1") { _ = try await $0.wipe("/dev/sdb1", on: "pve") },
        Call("POST /nodes/pve/disks/initgpt", "disk=%2Fdev%2Fsdb") { _ = try await $0.prepare("/dev/sdb", on: "pve") },
        Call("POST /cluster/firewall/groups", "comment=Sites&group=web") { try await $0.addSecurityGroup("web", comment: "Sites") },
        Call("POST /nodes/pve/network", "autostart=1&bridge_ports=eno2&cidr=10.0.0.1%2F24&iface=vmbr2&type=bridge") { client in
            var bridge = HostInterface(.bridge, named: "vmbr2")
            (bridge.address, bridge.ports) = ("10.0.0.1/24", ["eno2"])
            try await client.add(bridge, on: "pve")
        },
        Call("DELETE /nodes/pve/network/vmbr2") { try await $0.remove(HostInterface(.bridge, named: "vmbr2"), from: "pve") },
        Call("DELETE /cluster/metrics/server/maison") { try await $0.remove(metrics) },
        Call("DELETE /cluster/notifications/endpoints/webhook/telephone") { try await $0.remove(phone) },
        Call("POST /cluster/notifications/matchers", "mode=all&name=regle&target=telephone") { client in
            var rule = NotificationRule("regle")
            rule.targets = ["telephone"]
            try await client.add(rule)
        },
        Call("DELETE /cluster/notifications/matchers/regle") { try await $0.remove(NotificationRule("regle")) },
        Call("POST /nodes/pve/wakeonlan") { try await $0.wake("pve") },
        Call("DELETE /nodes/pve/storage/local/prunebackups", "prune-backups=keep-last%3D3") { _ = try await $0.prune(local, keeping: Retention([.last: 3])) },
        Call("DELETE /storage/nas") { try await $0.removeStorage("nas") },
        Call("PUT /cluster/acme/account/default", "contact=aris%40example.com") { _ = try await $0.change(contact: "aris@example.com", of: "default") },
        Call("DELETE /cluster/acme/account/default") { _ = try await $0.close("default") },
        Call("DELETE /cluster/acme/plugins/dns") { try await $0.delete("dns") },
        Call("POST /nodes/pve/certificates/acme/certificate", "force=1") { _ = try await $0.orderCertificate(for: "pve") },
        Call("PUT /nodes/pve/certificates/acme/certificate", "force=1") { _ = try await $0.renewCertificate(of: "pve") },
        Call("DELETE /nodes/pve/certificates/acme/certificate") { _ = try await $0.revokeCertificate(of: "pve") },
        Call("POST /nodes/pve/certificates/custom", "certificates=chain&force=1&key=secret&restart=1") { try await $0.install(certificate: "chain", key: "secret", on: "pve") },
        Call("DELETE /nodes/pve/certificates/custom", "restart=1") { try await $0.removeCertificate(of: "pve") },
        Call("PUT /nodes/pve/time", "timezone=Europe%2FParis") { try await $0.set(zone: "Europe/Paris", of: "pve") },
        Call("POST /nodes/pve/hosts", "data=127.0.0.1%20localhost%0A&digest=abc") { try await $0.write(hostsFile: "127.0.0.1 localhost", of: "pve", over: HostsFile(text: "", digest: "abc")) },
        Call("PUT /nodes/pve/subscription", "key=pve1c-0000000000") { try await $0.set(subscriptionKey: "pve1c-0000000000", of: "pve") },
        Call("POST /nodes/pve/subscription", "force=1") { try await $0.checkSubscription(of: "pve") },
        Call("DELETE /nodes/pve/subscription") { try await $0.removeSubscription(of: "pve") },
        Call("POST /nodes/pve/apt/update") { _ = try await $0.searchUpdates(for: "pve") },
    ]

    @Test(arguments: calls) func `goes where Proxmox expects it`(_ call: Call) async throws {
        // A new pool is then filled.
        let server = try StubServer([call.line: [.data(#""UPID:pve:0029A489:0F29D5D6:6B308956:job::root@pam!trame:""#)], "PUT /pools": [.data("null")]])
        let root = SignIn.Session(user: .root, ticket: "PVE:root@pam:1", csrfToken: "1:x")
        try await call.send(server.client(rootPass: { _ in root }))
        let request = try #require(server.requests.first)
        #expect(request.line.removingPercentEncoding == call.line)
        #expect((request.query ?? request.body).split(separator: "&").sorted() == call.sent.split(separator: "&").sorted())
    }

    @Test func `a seed is proved by a code as it is added`() async throws {
        let server = try StubServer("POST /access/tfa/camille@pve", .data("{}"))
        let root = SignIn.Session(user: .root, ticket: "PVE:root@pam:1", csrfToken: "1:x")
        try await server.client(rootPass: { _ in root }).add(CodeSeed(), to: Self.camille, on: "aris", named: "Téléphone", code: "123 456")
        let body = try #require(server.requests.first?.body)
        #expect(body.contains("type=totp") && body.contains("value=123456") && body.contains("totp=otpauth"))
    }
}
