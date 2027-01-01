import Foundation
import Testing
@testable import ProxmoxKit

struct CertificateTests {
    @Test func `the certificate visitors get is the one somebody has put there`() async throws {
        let list = #"[{"filename":"pve-root-ca.pem","subject":"/CN=Proxmox Virtual Environment/OU=1/O=PVE Cluster Manager CA","issuer":"/CN=Proxmox Virtual Environment/OU=1/O=PVE Cluster Manager CA","notafter":2000000000},{"filename":"pve-ssl.pem","subject":"/OU=PVE Cluster Node/O=Proxmox Virtual Environment/CN=pve.lan","issuer":"/CN=Proxmox Virtual Environment/OU=1/O=PVE Cluster Manager CA","notafter":1900000000,"san":["127.0.0.1","pve"]},{"filename":"pveproxy-ssl.pem","subject":"/CN=pve.example.com","issuer":"/C=US/O=Let's Encrypt/CN=R11","notafter":1810000000,"san":["pve.example.com"]}]"#
        let certificates = try await StubServer("GET /nodes/pve/certificates/info", .data(list)).client.certificates(of: "pve")
        #expect(certificates.shown?.subject == "pve.example.com" && certificates.shown?.issuer == "Let's Encrypt")
        // Without it, the one Proxmox has made for itself.
        #expect(Array(certificates.dropLast()).shown?.subject == "pve.lan")
    }

    @Test func `an order is read from both places, and written in one`() async throws {
        let server = try StubServer(["GET /nodes/pve/config": [.data(#"{"digest":"d1","acme":"account=home,domains=a.example.com","acmedomain0":"b.example.com,plugin=cloudflare","acmedomain3":"domain=c.example.com,alias=x.example.com"}"#)], "PUT /nodes/pve/config": [.data("null")]])
        var order = try await server.client.certificateOrder(of: "pve")
        #expect(order.account == "home" && order.domains == [.init(name: "a.example.com"), .init(name: "b.example.com", proof: "cloudflare"), .init(name: "c.example.com", alias: "x.example.com")])
        order.domains.removeLast()
        try await server.client.write(order, of: "pve")
        #expect(server.requests[1].body.removingPercentEncoding == "acme=account=home&acmedomain0=domain=a.example.com,plugin=standalone&acmedomain1=domain=b.example.com,plugin=cloudflare&delete=acmedomain2,acmedomain3,acmedomain4,acmedomain5&digest=d1")
    }

    @Test func `secrets go in base 64, and come back in either form`() async throws {
        let server = try StubServer([
            "GET /cluster/acme/plugins": [.data(#"[{"plugin":"standalone","type":"standalone"},{"plugin":"cloudflare","type":"dns","api":"cf","data":"CF_Token=abc=","validation-delay":60},{"plugin":"ovh","type":"dns","api":"ovh","data":"T1ZIX0FLPWs="}]"#)],
            "POST /cluster/acme/plugins": [.data("null")], "PUT /cluster/acme/plugins/cloudflare": [.data("null")],
        ])
        let proofs = try await server.client.domainProofs()
        #expect(proofs == [.web, DomainProof(id: "cloudflare", provider: "cf", secrets: ["CF_Token": "abc="], delay: .seconds(60)), DomainProof(id: "ovh", provider: "ovh", secrets: ["OVH_AK": "k"])])
        try await server.client.save(proofs[1], isNew: true)
        try await server.client.save(proofs[1], isNew: false)
        #expect(server.requests.dropFirst().map(\.body) == ["data=Q0ZfVG9rZW49YWJjPQ%3D%3D&validation-delay=60&api=cf&id=cloudflare&type=dns", "data=Q0ZfVG9rZW49YWJjPQ%3D%3D&validation-delay=60&api=cf"])
    }

    @Test func `an account is only opened with the terms it agreed to`() async throws {
        let server = try StubServer(["POST /cluster/acme/account": [.data(#""UPID:pve:0000ABCD:00000001:6B308956:acmeregister::root@pam:""#)]])
        _ = try await server.client.open(AccountRequest(contact: "a@example.com", authority: "https://ca.test", terms: "https://ca.test/terms"))
        #expect(server.requests[0].body.removingPercentEncoding == "name=default&contact=a@example.com&directory=https://ca.test&tos_url=https://ca.test/terms")
    }
}
