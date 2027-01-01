import Testing
@testable import ProxmoxKit

struct HostInterfaceTests {
    private static let bridge = #"{"type":"bridge","iface":"vmbr0","active":1,"autostart":1,"bridge_ports":"eno1","cidr":"192.168.1.125/24","address":"192.168.1.125","netmask":"24","gateway":"192.168.1.1","method":"static","method6":"manual","bridge_fd":"0","bridge_stp":"off","comments":"Maison\n"}"#

    private func network(_ entries: String, changes: String? = nil) async throws -> HostNetwork {
        let beside = changes.map { #","changes":"\#($0)""# } ?? ""
        return try await StubServer("GET /nodes/pve/network", .http(200, #"{"success":1,"data":[\#(entries)]\#(beside)}"#)).client.network(of: "pve")
    }

    @Test func `a bridge is read with its cards and its address`() async throws {
        let network = try await network(Self.bridge)
        let bridge = try #require(network.interfaces.first)
        #expect(bridge.kind == .bridge && bridge.isActive && bridge.startsWithHost)
        #expect(bridge.ports == ["eno1"])
        #expect(bridge.address == "192.168.1.125/24" && bridge.gateway == "192.168.1.1")
        #expect(bridge.comment == "Maison")
        #expect(network.pending == nil)
    }

    @Test func `what waits to be applied comes beside the answer`() async throws {
        #expect(try await network("", changes: "+auto vmbr2").pending == "+auto vmbr2")
        #expect(try await network("", changes: "").pending == nil)
    }

    @Test func `a change sends what stays, and names what goes`() async throws {
        let server = try StubServer("PUT /nodes/pve/network/vmbr0", .data("null"))
        let old = try #require(try await network(Self.bridge).interfaces.first)
        var new = old
        (new.address, new.gateway, new.isVLANAware) = ("", "", true)
        try await server.client.change(old, to: new, on: "pve")
        #expect(server.requests.first?.body == "type=bridge&autostart=1&bridge_ports=eno1&bridge_vlan_aware=1&comments=Maison&delete=cidr%2Cgateway")
    }

    @Test func `each kind only says what it has`() {
        var bond = HostInterface(.bond, named: "bond0")
        (bond.members, bond.mode, bond.hashPolicy, bond.primary) = (["eno1", "eno2"], "802.3ad", "layer3+4", "eno1")
        #expect(bond.options == ["autostart": "1", "slaves": "eno1 eno2", "bond_mode": "802.3ad", "bond_xmit_hash_policy": "layer3+4"])
        var named = HostInterface(.vlan, named: "invites")
        (named.parent, named.tag) = ("eno1", 20)
        #expect(named.options == ["autostart": "1", "vlan-raw-device": "eno1", "vlan-id": "20"])
        // Its name says it all.
        #expect(HostInterface(.vlan, named: "eno1.10").options == ["autostart": "1"])
    }

    @Test func `applying is a task, going back is not`() async throws {
        let server = try StubServer(["PUT /nodes/pve/network": [.data(#""UPID:pve:0000ABCD:00000001:6B308956:srvreload:networking:root@pam:""#)], "DELETE /nodes/pve/network": [.data("null")]])
        _ = try await server.client.applyNetwork(of: "pve")
        try await server.client.revertNetwork(of: "pve")
        #expect(server.requests.map(\.line) == ["PUT /nodes/pve/network", "DELETE /nodes/pve/network"])
    }
}
