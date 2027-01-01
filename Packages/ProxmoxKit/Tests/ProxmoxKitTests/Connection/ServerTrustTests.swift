import Foundation
import Testing
@testable import ProxmoxKit

/// Against a real TLS server: what matters here is decided during the handshake.
struct ServerTrustTests {
    private static let realms = LocalHTTPSServer.json(#"{"success":1,"data":[{"realm":"pam","type":"pam"}]}"#)
    private static let noResources = LocalHTTPSServer.json(#"{"success":1,"data":[]}"#)
    private static let otherCertificate = ServerTrust.pinned(CertificateFingerprint(certificate: Data("another".utf8)))

    private func address(of server: LocalHTTPSServer) throws -> ServerAddress {
        try ServerAddress(parsing: "127.0.0.1:\(server.port)")
    }

    @Test func `a probe reads the certificate and sends no credential`() async throws {
        let server = try await LocalHTTPSServer(answer: Self.realms)
        let probe = try await address(of: server).probe()

        #expect(probe.certificate.fingerprint.description == server.fingerprint)
        #expect(probe.certificate.commonName == "pve.test")
        #expect(probe.certificate.isTrustedBySystem == false)
        #expect(probe.certificate.trust == .pinned(probe.certificate.fingerprint))
        #expect(probe.realms.map(\.id) == ["pam"])

        let request = try #require(server.requests.first)
        #expect(request.hasPrefix("GET /api2/extjs/access/domains HTTP/1.1\r\n"))
        #expect(!request.localizedCaseInsensitiveContains("authorization:"))
        #expect(!request.localizedCaseInsensitiveContains("cookie:"))
    }

    @Test func `an accepted certificate is enough, whatever macOS thinks of it`() async throws {
        let server = try await LocalHTTPSServer(answer: Self.noResources)
        let address = try address(of: server)
        let certificate = try await address.probe().certificate

        let snapshot = try await ProxmoxClient(address: address, trust: certificate.trust, token: .sample).snapshot()
        #expect(snapshot == ClusterSnapshot(nodes: [], machines: [], storages: []))
        #expect(server.requests.last?.contains("Authorization: \(APIToken.sample.authorizationHeader)\r\n") == true)
    }

    /// macOS spends 3 seconds on an issuer it cannot reach, twice, then leaves that host alone for a while.
    /// Hence a different host each time, among those reserved for documentation.
    @Test func `an accepted certificate does not wait for its issuer`() async throws {
        let issuer = "http://\(["192.0.2", "198.51.100", "203.0.113"].randomElement()!).\(Int.random(in: 1...254))/authority.crt"
        let server = try await LocalHTTPSServer(answer: Self.noResources, issuerURL: issuer)
        let trust = ServerTrust.pinned(CertificateFingerprint(certificate: server.certificate))
        let client = ProxmoxClient(address: try address(of: server), trust: trust, token: .sample)
        let duration = try await ContinuousClock().measure { _ = try await client.snapshot() }
        #expect(duration < .seconds(2))
    }

    @Test func `another certificate stops everything before the credential leaves`() async throws {
        let server = try await LocalHTTPSServer(answer: Self.noResources)
        let address = try address(of: server)
        // The probe accepts anything. That must not open the way for the next connection.
        _ = try? await address.probe()
        let requestsBefore = server.requests.count

        let error = await #expect(throws: ProxmoxError.self) {
            try await ProxmoxClient(address: address, trust: Self.otherCertificate, token: .sample).snapshot()
        }
        guard case .untrustedCertificate(let presented) = error else {
            Issue.record("unexpected error: \(String(describing: error))")
            return
        }
        #expect(presented.fingerprint.description == server.fingerprint)
        #expect(server.requests.count == requestsBefore)
    }

    @Test func `a password does not reach a server with another certificate`() async throws {
        let server = try await LocalHTTPSServer(answer: Self.noResources)
        let signIn = SignIn(address: try address(of: server), trust: Self.otherCertificate)
        await #expect(throws: ProxmoxError.self) {
            try await signIn.begin(user: UserID(name: "root", realm: "pam"), password: "secret")
        }
        #expect(server.requests.isEmpty)
    }

    @Test func `a chain macOS rejects is reported with its certificate`() async throws {
        let server = try await LocalHTTPSServer(answer: Self.noResources)
        let client = ProxmoxClient(address: try address(of: server), trust: .system, token: .sample)
        let error = await #expect(throws: ProxmoxError.self) { try await client.snapshot() }
        guard case .untrustedCertificate(let presented) = error else {
            Issue.record("unexpected error: \(String(describing: error))")
            return
        }
        #expect(presented.fingerprint.description == server.fingerprint)
        #expect(server.requests.isEmpty)
    }

    /// A chain that macOS accepts cannot be made without touching the keychain, so only the rule itself is checked.
    @Test func `each kind of trust looks at one thing only`() {
        let fingerprint = CertificateFingerprint(certificate: Data("leaf".utf8))
        let valid = PresentedCertificate(fingerprint: fingerprint, commonName: nil, isTrustedBySystem: true)
        let selfSigned = PresentedCertificate(fingerprint: fingerprint, commonName: nil, isTrustedBySystem: false)

        #expect(ServerTrust.system.accepts(valid))
        #expect(!ServerTrust.system.accepts(selfSigned))
        #expect(ServerTrust.pinned(fingerprint).accepts(selfSigned))
        #expect(!Self.otherCertificate.accepts(valid))
        #expect(valid.trust == .system)
    }

    @Test(arguments: [
        "HTTP/1.1 200 OK\r\nContent-Length: 13\r\nConnection: close\r\n\r\n<html></html>",
        "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n",
        "HTTP/1.1 401 Unauthorized\r\nWWW-Authenticate: Basic\r\nContent-Length: 0\r\nConnection: close\r\n\r\n",
        "HTTP/1.1 503 Service Unavailable\r\nContent-Length: 0\r\nConnection: close\r\n\r\n",
        LocalHTTPSServer.json(#"{"status":"ok"}"#),
    ])
    func `a probe recognises that something else answers`(answer: String) async throws {
        let server = try await LocalHTTPSServer(answer: answer)
        let address = try address(of: server)
        await #expect(throws: ProxmoxError.notProxmox) { try await address.probe() }
    }

    @Test func `redirects are not followed`() async throws {
        let other = try await LocalHTTPSServer(answer: Self.noResources)
        let server = try await LocalHTTPSServer(
            answer: "HTTP/1.1 302 Found\r\nLocation: https://127.0.0.1:\(other.port)/\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
        )
        let address = try address(of: server)
        // The probe would accept the other certificate, so nothing else can explain that the second server is left alone.
        await #expect(throws: ProxmoxError.notProxmox) { try await address.probe() }
        #expect(server.requests.count == 1)
        #expect(other.requests.isEmpty)
    }

    @Test func `nobody at that address`() async throws {
        let error = await #expect(throws: ProxmoxError.self) { try await ServerAddress(parsing: "127.0.0.1:1").probe() }
        guard case .unreachable(let reason) = error else {
            Issue.record("unexpected error: \(String(describing: error))")
            return
        }
        #expect(!reason.isEmpty)
    }

    @Test func `a connection leaves nothing behind`() async throws {
        weak var gate: CertificateGate?
        do {
            let connection = ServerConnection(.lookOnly)
            gate = connection.gate
            #expect(gate != nil)
        }
        // The session lets go of its delegate on its own queue.
        for _ in 0..<100 where gate != nil { try await Task.sleep(for: .milliseconds(20)) }
        #expect(gate == nil)
    }
}
