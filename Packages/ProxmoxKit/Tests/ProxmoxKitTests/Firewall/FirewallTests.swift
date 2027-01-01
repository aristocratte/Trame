import Testing
@testable import ProxmoxKit

struct FirewallTests {
    private static let root = "GET /nodes/pve/qemu/109/firewall"

    @Test func `everything that is set, each part with its digest`() async throws {
        let server = try StubServer([
            "GET /cluster/firewall/options": [.data(#"{"enable":1,"policy_in":"DROP"}"#)],
            "\(Self.root)/options": [.data(#"{"enable":1,"policy_in":"REJECT","macfilter":"0","digest":"d0"}"#)],
            "\(Self.root)/rules": [.data(#"""
            [{"pos":0,"type":"in","action":"ACCEPT","enable":1,"macro":"SSH","source":"+office","iface":"net0","log":"nolog","comment":"Bureau","digest":"d1"},
             {"pos":1,"type":"group","action":"web","enable":0,"digest":"d1"},
             {"pos":2,"type":"out","action":"DROP","enable":1,"proto":"tcp","dest":"10.0.0.0/8","dport":"80,443","sport":"1024:65535","log":"info","digest":"d1"},
             {"pos":3,"type":"in","action":"ACCEPT","enable":1,"proto":"icmp","icmp-type":"echo-request","ipversion":4,"digest":"d1"}]
            """#)],
            "\(Self.root)/aliases": [.data(#"[{"name":"NAS","cidr":"192.168.1.10","ipversion":4,"digest":"d2"},{"name":"lan","cidr":"192.168.1.0/24","comment":"Maison","digest":"d2"}]"#)],
            "\(Self.root)/ipset": [.data(#"[{"name":"empty","digest":"d3"},{"name":"office","comment":"Au travail","digest":"d3"}]"#)],
            "\(Self.root)/ipset/empty": [.data("[]")],
            "\(Self.root)/ipset/office": [.data(#"[{"cidr":"10.1.0.0/16","digest":"d4"},{"cidr":"10.1.2.3","nomatch":1,"comment":"Mac","digest":"d4"}]"#)],
        ])
        var digests = Firewall.Digests()
        (digests[.options], digests[.rules], digests[.aliases], digests[.addressSets]) = ("d0", "d1", "d2", "d3")
        digests[.addresses(of: "office")] = "d4"

        let firewall = try await server.client.firewall(of: .machine(.sample(.virtualMachine)))
        #expect(firewall == Firewall(
            options: Configuration(["enable": "1", "policy_in": "REJECT", "macfilter": "0"]),
            rules: [
                FirewallRule(id: 0, macro: "SSH", source: "+office", card: "net0", comment: "Bureau"),
                FirewallRule(id: 1, direction: .group, action: "web", isOn: false),
                FirewallRule(
                    id: 2, direction: .outgoing, action: "DROP", transport: "tcp", sourcePort: "1024:65535", destination: "10.0.0.0/8",
                    destinationPort: "80,443", log: "info"
                ),
                FirewallRule(id: 3, transport: "icmp", icmpType: "echo-request"),
            ],
            aliases: [FirewallAlias(name: "NAS", address: "192.168.1.10"), FirewallAlias(name: "lan", address: "192.168.1.0/24", comment: "Maison")],
            addressSets: [
                AddressSet(name: "empty", entries: []),
                AddressSet(name: "office", comment: "Au travail", entries: [.init(address: "10.1.0.0/16"), .init(address: "10.1.2.3", isExcluded: true, comment: "Mac")]),
            ],
            digests: digests, datacenterIsOn: true
        ))
        #expect(firewall.options[.firewallIsOn])
        #expect(!firewall.options[.filtersHardwareAddresses])
        #expect(firewall.options[.outgoingPolicy] == "ACCEPT")
    }

    @Test func `a machine nobody has protected`() async throws {
        let root = "GET /nodes/pve/lxc/109/firewall"
        let server = try StubServer([
            "GET /cluster/firewall/options": [.data("{}")],
            "\(root)/options": [.data(#"{"digest":"da39a3ee5e6b4b0d3255bfef95601890afd80709"}"#)],
            "\(root)/rules": [.data("[]")], "\(root)/aliases": [.data("[]")], "\(root)/ipset": [.data("[]")],
        ])
        let firewall = try await server.client.firewall(of: .machine(.sample(.container)))
        #expect(firewall.options == Configuration())
        #expect(firewall.rules.isEmpty && firewall.aliases.isEmpty && firewall.addressSets.isEmpty)
        #expect(firewall.options[.allowsDHCP])
        #expect(firewall.datacenterIsOn == false)
    }

    @Test func `an account that may not see the datacenter still reads the firewall of its machine`() async throws {
        let root = "GET /nodes/pve/lxc/109/firewall"
        let server = try StubServer([
            "GET /cluster/firewall/options": [.refusal(status: 403, message: "Permission check failed (/, Sys.Audit)")],
            "\(root)/options": [.data(#"{"enable":1}"#)], "\(root)/rules": [.data("[]")], "\(root)/aliases": [.data("[]")], "\(root)/ipset": [.data("[]")],
        ])
        let firewall = try await server.client.firewall(of: .machine(.sample(.container)))
        #expect(firewall.options[.firewallIsOn])
        #expect(firewall.datacenterIsOn == nil)
    }

    @Test func `a host has rules and options, and uses the names of the datacenter`() async throws {
        let server = try StubServer([
            "GET /cluster/firewall/options": [.data(#"{"enable":0}"#)],
            "GET /nodes/pve/firewall/options": [.data(#"{"log_level_in":"info","nf_conntrack_max":300000,"digest":"d0"}"#)],
            "GET /nodes/pve/firewall/rules": [.data(#"[{"pos":0,"type":"forward","action":"DROP","enable":1,"digest":"d1"}]"#)],
        ])
        let firewall = try await server.client.firewall(of: .host("pve"))
        #expect(firewall.options[.hostIsFiltered])
        #expect(firewall.options[.incomingLog] == "info" && firewall.options[.mostConnections] == 300_000)
        #expect(firewall.rules == [FirewallRule(direction: .forwarded, action: "DROP")])
        #expect(firewall.datacenterIsOn == false)
    }

    /// Up for a minute, Proxmox gives the time it was put up at.
    @Test func `a firewall that is only up for a minute is up`() async throws {
        let server = try StubServer([
            "GET /cluster/firewall/options": [.data(#"{"enable":1798722000,"log_ratelimit":"enable=1,rate=5/minute,burst=10"}"#)],
            "GET /cluster/firewall/rules": [.data("[]")], "GET /cluster/firewall/aliases": [.data("[]")], "GET /cluster/firewall/ipset": [.data("[]")],
        ])
        let firewall = try await server.client.firewall(of: .datacenter)
        #expect(firewall.datacenterIsOn == true)
        var limit = LogLimit()
        (limit.lines, limit.unit, limit.burst) = (5, .minute, 10)
        #expect(firewall.options[.logLimit] == limit)
    }

    /// Leaving it out would hide a hole, or a wall.
    @Test func `a rule that cannot be read is reported`() async throws {
        let server = try StubServer(["\(Self.root)/options": [.data("{}")], "\(Self.root)/rules": [.data(#"[{"pos":0,"type":"sideways","action":"ACCEPT","enable":1}]"#)]])
        await #expect(throws: ProxmoxError.unexpectedResponse(#"/nodes/pve/qemu/109/firewall/rules[0].type: unknown direction "sideways""#)) {
            try await server.client.firewall(of: .machine(.sample(.virtualMachine)))
        }
    }

    @Test func `ready-made services, by name`() async throws {
        let server = try StubServer("GET /cluster/firewall/macros", .data(#"[{"macro":"SSH","descr":"Secure shell traffic"},{"macro":"HTTPS","descr":""},{"macro":"BGP"}]"#))
        #expect(try await server.client.firewallMacros() == [
            FirewallMacro(name: "BGP", summary: ""), FirewallMacro(name: "HTTPS", summary: ""), FirewallMacro(name: "SSH", summary: "Secure shell traffic"),
        ])
    }
}
