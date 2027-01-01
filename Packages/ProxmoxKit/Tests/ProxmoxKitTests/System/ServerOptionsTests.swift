import Testing
@testable import ProxmoxKit

struct ServerOptionsTests {
    private static let answer = #"{"keyboard":"fr","migration":{"type":"secure","network":"10.0.0.0/24"},"bwlimit":"clone=51200","tag-style":{"color-map":"web:F2682A;base:1f6feb:ffffff","shape":"full"},"registered-tags":["a","b"],"next-id":{"lower":"200","unique":1},"description":"","allowed-tags":["x"]}"#

    @Test func `options are read whether Proxmox takes them apart or not`() async throws {
        let options = try await StubServer("GET /cluster/options", .data(Self.answer)).client.serverOptions()
        #expect(options.keyboard == "fr" && options.language == nil)
        #expect(options.movingNetwork == "10.0.0.0/24" && options.encryptsMoves)
        #expect(options[limit: .clone] == 51200 && options[limit: .restore] == nil)
        #expect(options.tagColors == [.init(tag: "web", ground: "f2682a"), .init(tag: "base", ground: "1f6feb", ink: "ffffff")] && options.tagShape == .full)
        #expect(options.reservedTags == ["a", "b"] && options.firstNumber == 200)
    }

    @Test func `only what is different is sent, and what is not known is kept`() async throws {
        let server = try StubServer(["GET /cluster/options": [.data(Self.answer)], "PUT /cluster/options": [.data("null")]])
        let known = try await server.client.serverOptions()
        var options = known
        options.keyboard = nil
        options.firstNumber = 300
        options.lastNumber = 399
        options[limit: .clone] = nil
        options.greeting = "Bonjour"
        try await server.client.change(options, from: known)
        #expect(server.requests[1].body == "consent-text=Qm9uam91cg%3D%3D&next-id=lower%3D300%2Cunique%3D1%2Cupper%3D400&delete=bwlimit%2Ckeyboard")
        try await server.client.change(known, from: known)
        #expect(server.requests.count == 2)
    }

    @Test func `a network for moves always goes with its kind`() {
        var options = ServerOptions()
        options.movingNetwork = "10.0.0.0/24"
        #expect(options["migration"] == "type=secure,network=10.0.0.0/24")
        options.encryptsMoves = false
        options.movingNetwork = nil
        #expect(options["migration"] == "type=insecure")
        options.encryptsMoves = true
        #expect(options["migration"] == nil)
    }
}
