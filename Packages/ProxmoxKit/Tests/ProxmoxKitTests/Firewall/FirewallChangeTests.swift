import Testing
@testable import ProxmoxKit

struct FirewallChangeTests {
    /// As if the firewall on screen had been read with these.
    private static let digests: Firewall.Digests = {
        var digests = Firewall.Digests()
        (digests[.options], digests[.rules], digests[.aliases], digests[.addressSets]) = ("d0", "d1", "d2", "d3")
        digests[.addresses(of: "office")] = "d4"
        return digests
    }()

    /// Makes a change and returns what Proxmox received.
    private func request(_ change: FirewallChange, on kind: Machine.Kind = .container, at line: String) async throws -> StubServer.Request {
        let (method, path) = (line.prefix { $0 != " " }, line.drop { $0 != " " }.dropFirst())
        let server = try StubServer("\(method) /nodes/pve/\(kind.rawValue)/109/firewall/\(path)", .data("null"))
        try await server.client.change(change, of: .machine(.sample(kind)), digests: Self.digests)
        #expect(server.requests.count == 1)
        return try #require(server.requests.first)
    }

    @Test(arguments: [Machine.Kind.virtualMachine, .container])
    func `options are written, or forgotten`(kind: Machine.Kind) async throws {
        let old = Configuration(["enable": "1", "policy_in": "ACCEPT", "dhcp": "1", "log_level_in": "info"])
        var new = old
        new[.firewallIsOn] = false
        new[.incomingPolicy] = "REJECT"
        new[.incomingLog] = "nolog"
        new[.allowsNeighborDiscovery] = false
        #expect(try await request(.options(ConfigurationChange(from: old, to: new)), on: kind, at: "PUT options").body
            == "ndp=0&policy_in=REJECT&delete=enable%2Clog_level_in&digest=d0")
    }

    /// Proxmox checks no digest there: nothing is overwritten.
    @Test func `a new rule only says what it has`() async throws {
        let rule = FirewallRule(
            id: 7, direction: .outgoing, action: "DROP", isOn: false, transport: "tcp", source: "guest/lan", sourcePort: "1024:65535",
            destination: "10.0.0.0/8", destinationPort: "80,443", card: "net0", log: "info", comment: "Ménage & co"
        )
        #expect(try await request(.addRule(rule), at: "POST rules").body == "type=out&action=DROP&enable=0&proto=tcp&source=guest%2Flan&sport=1024%3A65535"
            + "&dest=10.0.0.0%2F8&dport=80%2C443&iface=net0&log=info&comment=M%C3%A9nage%20%26%20co")
        #expect(try await request(.addRule(FirewallRule(direction: .group, action: "web")), at: "POST rules").body == "type=group&action=web&enable=1")
    }

    /// What is only left out keeps its old value.
    @Test func `a field that is turned off is really cleared`() async throws {
        let rule = FirewallRule(id: 2, macro: "SSH", source: "+office", comment: "")
        #expect(try await request(.replaceRule(rule), at: "PUT rules/2").body == "type=in&action=ACCEPT&enable=1&macro=SSH&source=%2Boffice"
            + "&delete=\("proto,sport,dest,dport,iface,log,comment,icmp-type".percentEncoded)&digest=d1")
    }

    @Test func `a kind of ICMP message goes with ICMP`() async throws {
        var rule = FirewallRule(transport: "icmp", icmpType: "echo-request")
        #expect(try await request(.addRule(rule), at: "POST rules").body == "type=in&action=ACCEPT&enable=1&proto=icmp&icmp-type=echo-request")
        rule.transport = "tcp"
        #expect(try await request(.addRule(rule), at: "POST rules").body == "type=in&action=ACCEPT&enable=1&proto=tcp")
    }

    /// Proxmox puts the rule before the one that is at `moveto` when it is asked, and last when there is none.
    @Test(arguments: 0..<4, 0..<4)
    func `a rule ends up at the place it was given`(from: Int, to: Int) async throws {
        let body = try await request(.moveRule(from, to: to), at: "PUT rules/\(from)").body
        let fields = Fields(body.replacing("&", with: ","))
        #expect(fields["digest"] == "d1")

        let moveto = try #require(fields["moveto"].flatMap(Int.init))
        let rules = [0, 1, 2, 3]
        var moved = rules.flatMap { rule in rule == from ? [] : rule == moveto ? [from, rule] : [rule] }
        if moveto >= rules.count { moved.append(from) }
        if moveto == from { moved = rules }
        #expect(moved.firstIndex(of: from) == to)
        #expect(moved.sorted() == rules)
    }

    @Test func `what goes takes the digest of its own part`() async throws {
        #expect(try await request(.removeRule(2), at: "DELETE rules/2").query == "digest=d1")
        #expect(try await request(.removeAlias("lan"), at: "DELETE aliases/lan").query == "digest=d2")
        let address = try await request(.removeAddress("10.1.0.0/16", from: "office"), at: "DELETE ipset/office/10.1.0.0/16")
        #expect(address.line == "DELETE /nodes/pve/lxc/109/firewall/ipset/office/10.1.0.0%2F16")
        #expect(address.query == "digest=d4")
        // Unless told, Proxmox refuses to remove a set that has addresses in it.
        #expect(try await request(.removeSet("office"), at: "DELETE ipset/office").query == "force=1")
    }

    @Test func `a name is changed where it is`() async throws {
        #expect(try await request(.replaceAlias("lan", by: FirewallAlias(name: "lan", address: "10.0.0.0/8")), at: "PUT aliases/lan").body == "cidr=10.0.0.0%2F8&digest=d2")
        #expect(try await request(.replaceAlias("lan", by: FirewallAlias(name: "maison", address: "10.0.0.0/8", comment: "Ici")), at: "PUT aliases/lan").body
            == "rename=maison&cidr=10.0.0.0%2F8&comment=Ici&digest=d2")
        // An emptied comment has to be said.
        #expect(try await request(.renameSet("office", to: "bureau", comment: ""), at: "POST ipset").body == "name=bureau&rename=office&comment=&digest=d3")
    }

    @Test(arguments: [
        (FirewallPlace.datacenter, "/cluster/firewall/rules"), (.host("pve"), "/nodes/pve/firewall/rules"), (.group("web"), "/cluster/firewall/groups/web"),
    ])
    func `the server, its hosts and its groups have rules of their own`(place: FirewallPlace, path: String) async throws {
        let server = try StubServer(["PUT \(path)/0": [.data("null")], "POST \(path)": [.data("null")]])
        try await server.client.change(.replaceRule(FirewallRule(id: 0, macro: "SSH")), of: place, digests: Self.digests)
        try await server.client.change(.addRule(FirewallRule(macro: "SSH")), of: place, digests: Self.digests)
        #expect(server.requests.map(\.line) == ["PUT \(path)/0", "POST \(path)"])
    }

    @Test func `names for addresses`() async throws {
        #expect(try await request(.addAlias(FirewallAlias(name: "lan", address: "192.168.1.0/24", comment: "Maison")), at: "POST aliases").body
            == "name=lan&cidr=192.168.1.0%2F24&comment=Maison")
        #expect(try await request(.addSet(name: "office", comment: ""), at: "POST ipset").body == "name=office")
        #expect(try await request(.addAddress(.init(address: "10.1.0.0/16"), to: "office"), at: "POST ipset/office").body == "cidr=10.1.0.0%2F16")
        #expect(try await request(.addAddress(.init(address: "10.1.2.3", isExcluded: true), to: "office"), at: "POST ipset/office").body == "cidr=10.1.2.3&nomatch=1")
        #expect(try await request(.addAddress(.init(address: "10.1.2.3", comment: "Mac"), to: "office"), at: "POST ipset/office").body == "cidr=10.1.2.3&comment=Mac")
    }
}
