import ProxmoxKit
import Testing
@testable import Trame

struct HostNetworkTests {
    private func network() async throws -> (any HostNetworkLink, HostNetwork) {
        let link = RecordedLink(pace: 0).parts.network
        return (link, try await link.network(of: "aris"))
    }

    @Test func `a card can only be in one bridge, and a bridge in none`() async throws {
        let (_, network) = try await network()
        #expect(network.freeName("vmbr") == "vmbr2")
        // It is already in vmbr0.
        #expect(network.free(for: HostInterface(.bridge, named: "vmbr2")).isEmpty)
        let own = try #require(network.interfaces.first { $0.name == "vmbr0" })
        #expect(network.free(for: own) == ["eno1"])
    }

    @Test func `nothing is in use before it is applied`() async throws {
        let link = RecordedLink(pace: 0)
        let part = link.parts.network
        try await part.add(HostInterface(.bridge, named: "vmbr2"), on: "aris")
        #expect(try await part.network(of: "aris").pending?.contains("+auto vmbr2") == true)
        _ = try await link.outcome(of: part.applyNetwork(of: "aris"))
        let network = try await part.network(of: "aris")
        #expect(network.pending == nil && network.names.contains("vmbr2"))
        try await part.remove(HostInterface(.bridge, named: "vmbr2"), from: "aris")
        try await part.revertNetwork(of: "aris")
        #expect(try await part.network(of: "aris").names.contains("vmbr2"))
    }

    @Test(arguments: [("vmbr2", true), ("eno1.10", true), ("vmbr0", false), ("2x", false), ("un-pont", false), ("beaucouptroplong", false)])
    func `a name is one Linux takes, and nobody has`(name: String, isRight: Bool) {
        #expect((InterfaceName.check(name, besides: ["vmbr0"]) == .valid) == isRight)
    }
}
