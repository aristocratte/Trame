import Foundation
import Network
import Testing
@testable import ProxmoxKit

struct FirewallRaisingTests {
    private static let options = "PUT /cluster/firewall/options"
    private static let service = "GET /nodes/pve/services/pve-firewall/state"

    /// What was written while the firewall was being put up.
    private func raise(isLetIn: Bool, isRehearsed: Bool = true, service: String = "running") async throws -> (FirewallRaising, written: [String]) {
        let server = try StubServer([Self.options: Array(repeating: .data("null"), count: 2), Self.service: [.data(#"{"state":"\#(service)"}"#)]])
        let outcome = try await server.client.raiseFirewall(watchedBy: ["pve"], isRehearsed: isRehearsed) { isLetIn }
        return (outcome, server.requests.filter { $0.line == Self.options }.map(\.body))
    }

    @Test func `it is up for a minute, then for good once somebody has come in`() async throws {
        let (outcome, written) = try await raise(isLetIn: true)
        #expect(outcome == .isUp)
        #expect(written == ["enable=2", "enable=1"])
    }

    @Test func `when nobody comes in any more it is never up for good`() async throws {
        let (outcome, written) = try await raise(isLetIn: false)
        #expect(outcome == .shutUsOut)
        #expect(written == ["enable=2", "delete=enable"])
    }

    /// The minute would never end.
    @Test func `nothing is tried when nobody would take it down again`() async throws {
        let (outcome, written) = try await raise(isLetIn: true, service: "dead")
        #expect(outcome == .isUnwatched("pve"))
        #expect(written.isEmpty)
    }

    @Test func `the newer firewall has no such minute`() async throws {
        #expect(try await raise(isLetIn: true, isRehearsed: false).written == ["enable=1"])
        #expect(try await raise(isLetIn: false, isRehearsed: false).written == ["enable=1", "delete=enable"])
    }

    /// With the minute, it ends without us. Without it the firewall is still up, and that has to be known.
    @Test func `it is only said to be down when it is`() async throws {
        func server() throws -> StubServer { try StubServer([Self.options: [.data("null"), .failure(.timedOut)], Self.service: [.data(#"{"state":"running"}"#)]]) }
        #expect(try await server().client.raiseFirewall(watchedBy: ["pve"], isRehearsed: true) { false } == .shutUsOut)
        await #expect(throws: ProxmoxError.self) { try await server().client.raiseFirewall(watchedBy: ["pve"], isRehearsed: false) { false } }
    }

    @Test func `the hosts and their addresses`() async throws {
        let server = try StubServer("GET /cluster/status", .data(#"[{"type":"cluster","name":"maison"},{"type":"node","name":"pve","ip":"192.168.1.10","local":1},{"type":"node","name":"lab"}]"#))
        #expect(try await server.client.hostAddresses() == ["pve": "192.168.1.10"])
    }

    @Test(.timeLimit(.minutes(1))) func `the address one comes from is that of the connection`() async throws {
        let listener = try NWListener(using: .tcp, on: .any)
        listener.newConnectionHandler = { $0.start(queue: .global()) }
        let ports = AsyncStream { continuation in
            listener.stateUpdateHandler = { state in if case .ready = state { continuation.yield(listener.port?.rawValue ?? 0) } }
            listener.start(queue: .global())
        }
        let port = try #require(await ports.first { _ in true })
        let client = ProxmoxClient(address: try ServerAddress(parsing: "127.0.0.1:\(port)"), trust: .system, token: .sample)
        #expect(await client.wayIn() == WayIn(source: "127.0.0.1", destination: "127.0.0.1"))
        listener.cancel()
    }
}

struct SecurityGroupTests {
    @Test func `each group comes with its rules`() async throws {
        let server = try StubServer([
            "GET /cluster/firewall/groups": [.data(#"[{"group":"vide","digest":"d"},{"group":"web","comment":"Sites","digest":"d"}]"#)],
            "GET /cluster/firewall/groups/vide": [.data("[]")],
            "GET /cluster/firewall/groups/web": [.data(#"[{"pos":0,"type":"in","action":"ACCEPT","enable":1,"macro":"HTTPS"}]"#)],
        ])
        #expect(try await server.client.securityGroups() == [SecurityGroup(name: "vide"), SecurityGroup(name: "web", comment: "Sites", rules: [FirewallRule(macro: "HTTPS")])])
    }

    /// Proxmox refuses to remove a group that has rules in it.
    @Test func `a group goes after its rules, the last one first`() async throws {
        let root = "/cluster/firewall/groups/web"
        let server = try StubServer([
            "GET \(root)": [.data(#"[{"pos":0,"type":"in","action":"ACCEPT"},{"pos":1,"type":"in","action":"DROP"}]"#)],
            "DELETE \(root)/0": [.data("null")], "DELETE \(root)/1": [.data("null")], "DELETE \(root)": [.data("null")],
        ])
        try await server.client.removeSecurityGroup("web")
        #expect(server.requests.map(\.line) == ["GET \(root)", "DELETE \(root)/1", "DELETE \(root)/0", "DELETE \(root)"])
    }

    @Test func `under the same name only its comment changes`() async throws {
        let server = try StubServer("POST /cluster/firewall/groups", .data("null"))
        try await server.client.renameSecurityGroup("web", to: "web", comment: "")
        #expect(server.requests.map(\.body) == ["group=web&rename=web&comment="])
    }
}

struct FirewallLogTests {
    private static let path = "GET /nodes/pve/firewall/log"
    private static let refused = "0 6 PVEFW-HOST-IN 31/Dec/2026:14:39:51 +0100 policy DROP: IN=vmbr0 OUT= PHYSIN=eno1 MAC=00:11:22:33:44:55:66:77:88:99:aa:bb:08:00 SRC=192.168.1.50 DST=192.168.1.10 LEN=60 TOS=0x00 PREC=0x00 TTL=64 ID=4242 DF PROTO=TCP SPT=51234 DPT=22 SEQ=1 ACK=0 WINDOW=64240 SYN URGP=0"

    private func answer(_ lines: [(Int, String)], total: Int) -> StubServer.Reply {
        let data = lines.map { #"{"n":\#($0.0),"t":"\#($0.1)"}"# }.joined(separator: ",")
        return .http(200, #"{"success":1,"data":[\#(data)],"total":\#(total)}"#)
    }

    @Test func `the last lines say who was turned away, and when`() async throws {
        let ping = "0 6 GROUP-web-IN 01/Jan/2027:00:00:01 +0000 DROP: IN=vmbr0 SRC=10.0.0.9 DST=192.168.1.10 PROTO=ICMP TYPE=8 CODE=0"
        let server = try StubServer([Self.path: [answer([(1, "0 5 - 30/Dec/2026:14:39:51 +0100 starting pvefw logger")], total: 900), answer([(899, Self.refused), (900, ping)], total: 900)]])
        let log = try await server.client.firewallLog(of: .host("pve"), after: nil)
        #expect(server.requests.last?.query == "start=600&limit=1000")
        #expect(log == FirewallLog(entries: [
            FirewallLogEntry(
                id: 899, date: Date(timeIntervalSince1970: 1_798_724_391), chain: "PVEFW-HOST-IN", action: "DROP", isByPolicy: true, source: "192.168.1.50",
                destination: "192.168.1.10", transport: "tcp", destinationPort: 22
            ),
            FirewallLogEntry(
                id: 900, date: Date(timeIntervalSince1970: 1_798_761_601), chain: "GROUP-web-IN", action: "DROP", isByPolicy: false, source: "10.0.0.9",
                destination: "192.168.1.10", transport: "icmp", destinationPort: nil
            ),
        ], end: 900))
    }

    @Test func `an empty journal is followed from its first line`() async throws {
        let server = try StubServer([Self.path: [answer([(1, "no content")], total: 1), answer([(1, "no content")], total: 1), answer([(1, Self.refused)], total: 1)]])
        #expect(try await server.client.firewallLog(of: .host("pve"), after: nil) == FirewallLog(entries: [], end: 0))
        #expect(try await server.client.firewallLog(of: .host("pve"), after: 0).entries.map(\.id) == [1])
    }

    @Test func `it starts again from nothing at night`() async throws {
        let server = try StubServer([Self.path: [answer([], total: 3), answer([(3, Self.refused)], total: 3)]])
        #expect(try await server.client.firewallLog(of: .host("pve"), after: 900).end == 3)
        #expect(server.requests.map(\.query) == ["start=900&limit=1000", "start=0&limit=1000"])
    }

    @Test func `the datacenter keeps none`() async throws {
        #expect(try await StubServer([:]).client.firewallLog(of: .datacenter, after: nil) == FirewallLog(entries: [], end: 0))
    }
}
