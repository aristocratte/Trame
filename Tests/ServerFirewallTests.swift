import Foundation
import ProxmoxKit
import Testing
@testable import Trame

private let lan = try! AddressRange("192.168.1.0/24")
private let tailscale = try! AddressRange("100.64.0.0/10")

/// From where this Mac knocks: `100.101.7.12`, or home.
private func doorstep(_ source: String, to server: String) -> Doorstep { Doorstep(WayIn(source: source, destination: server), localNetwork: lan) }
private let away = doorstep("100.101.7.12", to: "100.101.7.1")
private let home = doorstep("192.168.1.20", to: "192.168.1.125")
/// Behind a router that puts its own address in place of ours.
private let hidden = doorstep("10.8.0.4", to: "203.0.113.7")

struct HostWallTests {
    private func wall(_ rules: [FirewallRule], own: [FirewallRule] = [], groups: [SecurityGroup] = [], policy: String = "DROP", names: Firewall = Firewall()) -> HostWall {
        var whole = names
        (whole.options, whole.rules) = (Configuration(["enable": "1", "policy_in": policy]), rules)
        return HostWall(whole: whole, own: Firewall(rules: own), groups: groups, localNetwork: lan)
    }

    private func answers(_ wall: HostWall, to doorstep: Doorstep) -> [Guess] { Door.allCases.map { wall.lets(doorstep.arrival(at: $0)) } }

    @Test func `without any rule only the local network gets in, and nobody is filtered as long as it is off`() {
        #expect(answers(wall([]), to: home) == [.yes, .yes])
        #expect(answers(wall([]), to: away) == [.no, .no])
        #expect(answers(wall([], policy: "ACCEPT"), to: away) == [.yes, .yes])
        #expect(answers(HostWall(localNetwork: lan), to: away) == [.yes, .yes])
        var hostIsOut = wall([])
        hostIsOut.own.options[.hostIsFiltered] = false
        #expect(answers(hostIsOut, to: away) == [.yes, .yes])
    }

    /// What Proxmox lets in by itself comes after the rules: one of them can shut the local network out too.
    @Test func `the first rule that is about it decides, those of the host before the others`() {
        let (door, nothing) = (FirewallRule(transport: "tcp", source: "100.64.0.0/10", destinationPort: "22,8006"), FirewallRule(action: "DROP"))
        #expect(answers(wall([door, nothing]), to: away) == [.yes, .yes])
        #expect(answers(wall([nothing, door]), to: away) == [.no, .no])
        #expect(answers(wall([door], own: [nothing]), to: away) == [.no, .no])
        #expect(answers(wall([nothing]), to: home) == [.no, .no])
        #expect(answers(wall([FirewallRule(isOn: false, macro: "SSH"), FirewallRule(direction: .outgoing, macro: "SSH")]), to: away) == [.no, .no])
        #expect(answers(wall([FirewallRule(macro: "SSH")]), to: away) == [.no, .yes])
        #expect(answers(wall([FirewallRule(action: "REJECT", macro: "SSH")]), to: home) == [.yes, .no])
    }

    @Test func `names stand for what they are saved under`() {
        let names = Firewall(
            aliases: [FirewallAlias(name: "Mac", address: "100.101.7.12")],
            addressSets: [AddressSet(name: "amis", entries: [.init(address: "100.64.0.0/10"), .init(address: "100.101.7.12", isExcluded: true)]), AddressSet(name: "moi", entries: [.init(address: "dc/mac")])]
        )
        #expect(wall([FirewallRule(source: "dc/mac")], names: names).lets(away.arrival(at: .pages)) == .yes)
        #expect(wall([FirewallRule(source: "+dc/moi")], names: names).lets(away.arrival(at: .pages)) == .yes)
        // The narrowest entry decides.
        #expect(wall([FirewallRule(source: "+amis")], names: names).lets(away.arrival(at: .pages)) == .no)
        // A name nobody knows is not counted on.
        #expect(wall([FirewallRule(source: "+partis")], names: names).lets(away.arrival(at: .pages)) == .unsure)
    }

    @Test func `two sets mean something by their names alone`() {
        func with(_ name: String) -> Firewall { Firewall(addressSets: [AddressSet(name: name, entries: [.init(address: "100.64.0.0/10")])]) }
        #expect(answers(wall([], names: with("management")), to: away) == [.yes, .yes])
        #expect(answers(wall([FirewallRule()], names: with("blacklist")), to: away) == [.no, .no])
        let moved = Firewall(aliases: [FirewallAlias(name: "local_network", address: "10.0.0.0/8")])
        #expect(answers(wall([], names: moved), to: home) == [.no, .no])
    }

    @Test func `a group counts where it is inserted`() {
        let group = SecurityGroup(name: "admin", rules: [FirewallRule(action: "DROP", macro: "SSH"), FirewallRule(id: 1, source: "100.64.0.0/10")])
        #expect(answers(wall([FirewallRule(direction: .group, action: "admin")], groups: [group]), to: away) == [.yes, .no])
        #expect(answers(wall([FirewallRule(direction: .group, action: "parti")], groups: [group]), to: away) == [.no, .no])
        #expect(answers(wall([FirewallRule(direction: .group, action: "admin", card: "tailscale0")], groups: [group]), to: away) == [.yes, .no])
        #expect(answers(wall([FirewallRule(direction: .group, action: "admin", card: "vmbr0")], groups: [group]), to: away) == [.no, .no])
    }

    @Test func `what cannot be told from here is not promised`() {
        #expect(hidden.visitor == nil)
        #expect(answers(wall([]), to: hidden) == [.unsure, .unsure])
        #expect(answers(wall([FirewallRule(transport: "tcp", destinationPort: "8006")]), to: hidden) == [.yes, .unsure])
        // By a card we know nothing of.
        #expect(wall([FirewallRule(action: "DROP", card: "vmbr1")]).lets(home.arrival(at: .pages)) == .unsure)
    }

    @Test(arguments: [
        ("SSH", "tcp", 22, true), ("DNS", "udp", 53, true), ("DNS", "tcp", 53, true), ("HTTPS", "udp", 443, false), ("Ceph", "tcp", 6900, true), ("Ceph", "tcp", 3400, false),
        ("IPsec", "udp", 500, true), ("IPsec", "tcp", 500, false), ("BitTorrent", "udp", 6881, true), ("BitTorrent", "udp", 6885, false), ("Ping", "icmp", nil, true), ("GRE", "gre", nil, true),
    ] as [(String, String, Int?, Bool)])
    func `a service is known by its ports`(name: String, transport: String, port: Int?, isIt: Bool) {
        #expect(Service.named(name).covers(transport, port: port) == Guess(isIt))
        #expect(Service.named("Inconnu").covers("tcp", port: 22) == .unsure)
    }
}

struct OpeningTests {
    private let nothing = HostWall(localNetwork: lan)

    @Test func `coming in through Tailscale, its devices are let in, and nothing that would shut the door is offered`() {
        #expect(Opening.advised(at: away, through: nothing) == .tailscale(tailscale))
        #expect(Opening.offered(at: away, through: nothing) == [.thisMac(try! AddressRange("100.101.7.12")), .tailscale(tailscale), .everybody])
        #expect(Opening.tailscale(tailscale).rule == FirewallRule(transport: "tcp", source: "100.64.0.0/10", destinationPort: "22,8006", comment: "Tailscale"))
        for opening in Opening.offered(at: away, through: nothing) { #expect(nothing.raised(letting: opening).lets(away.arrival(at: .pages)) == .yes) }
    }

    @Test func `at home nothing has to be added, and Tailscale can be`() {
        #expect(Opening.advised(at: home, through: nothing) == .asWritten)
        #expect(Opening.offered(at: home, through: nothing) == [.asWritten, .tailscale(tailscale), .everybody])
    }

    @Test func `when nobody knows where this Mac comes from, the only sure way is everybody`() {
        #expect(Opening.advised(at: hidden, through: nothing) == .everybody)
    }

    @Test func `a door that is written already is not added twice`() {
        var wall = nothing.raised(letting: .tailscale(tailscale))
        wall.whole.options[.firewallIsOn] = false
        #expect(Opening.advised(at: away, through: wall) == .asWritten)
        #expect(!Opening.offered(at: away, through: wall).contains(.tailscale(tailscale)))
    }
}

@Suite(.timeLimit(.minutes(1)))
struct ServerFirewallDeskTests {
    private let session = ServerSession(name: "aris", link: RecordedLink(pace: 0))
    private let desk: ServerFirewallDesk

    init() async {
        await session.refresh()
        desk = ServerFirewallDesk(session, node: "aris")
        await desk.load()
    }

    private func settled() async {
        while desk.work != nil { await Task.yield() }
        await desk.load()
    }

    @Test func `it goes up with the door of this Mac, and its last rule does not leave without a word`() async throws {
        #expect(!desk.whole.firewall.options[.firewallIsOn])
        desk.raise(letting: .advised(at: desk.doorstep, through: desk.wall()), filteringHosts: true)
        await settled()
        #expect(desk.setback == nil)
        #expect(desk.wall().isUp && desk.openness(of: desk.wall()) == .yes)
        #expect(desk.whole.firewall.rules.map(\.comment) == ["Tailscale"])

        desk.whole.ask(.removeRule(0))
        #expect(desk.whole.closing != nil && desk.whole.closing?.letIn == nil)
        #expect(desk.whole.firewall.rules.count == 1)
        // Above it, a rule that turns everybody away comes with a door.
        desk.whole.closing = nil
        desk.whole.ask(.addRule(FirewallRule(action: "DROP")))
        desk.whole.closing?.letIn?()
        #expect(desk.whole.firewall.rules.map(\.comment) == ["Tailscale", nil, "Tailscale"])
        #expect(desk.openness(of: desk.wall()) == .yes)
        // One that changes nothing for this Mac is written at once.
        desk.whole.closing = nil
        desk.own.ask(.addRule(FirewallRule(action: "DROP", macro: "SMB")))
        #expect(desk.own.closing == nil && desk.own.firewall.rules.count == 1)
    }

    @Test func `up without a door, it would shut this Mac out: it is down again, and that is said`() async {
        desk.raise(letting: .asWritten, filteringHosts: true)
        await settled()
        #expect(desk.setback?.contains("ne répondait plus à ce Mac") == true)
        #expect(!desk.whole.firewall.options[.firewallIsOn])
    }

    @Test func `the machines alone can be filtered, and the server stays as it was`() async {
        desk.raise(letting: .tailscale(tailscale), filteringHosts: false)
        await settled()
        #expect(desk.whole.firewall.options[.firewallIsOn] && !desk.wall().isUp)
        #expect(desk.whole.firewall.rules.isEmpty)
        // Later on, the server too: a door comes with it.
        desk.own.binding(.hostIsFiltered).wrappedValue = true
        #expect(!desk.own.firewall.options[.hostIsFiltered])
        desk.own.closing?.letIn?()
        while !desk.wall().isUp { await Task.yield() }
        #expect(desk.openness(of: desk.wall()) == .yes)
        // Written for all, not for this host alone.
        #expect(desk.whole.firewall.rules.map(\.comment) == ["Tailscale"] && desk.own.firewall.rules.isEmpty)
    }

    @Test func `a group and a name say who uses them, and machines can use both`() async throws {
        let link = session.link.parts.firewall
        let machine = try #require(session.snapshot?.machines.first { $0.id == 110 })
        try await link.addSecurityGroup("web", comment: "")
        await #expect(throws: ProxmoxError.self) { try await link.change(.addRule(FirewallRule(macro: "HTTPS", source: "+dc/amis")), of: .group("web"), digests: .init()) }
        try await link.change(.addAlias(FirewallAlias(name: "bureau", address: "192.168.1.42")), of: .datacenter, digests: .init())
        try await link.change(.addSet(name: "amis", comment: ""), of: .datacenter, digests: .init())
        try await link.change(.addAddress(.init(address: "bureau"), to: "amis"), of: .datacenter, digests: .init())
        for rule in [FirewallRule(direction: .group, action: "web"), FirewallRule(source: "dc/bureau")] { try await link.change(.addRule(rule), of: .machine(machine), digests: .init()) }
        await desk.load()
        func uses() -> SharedUses { SharedUses(host: "aris", wall: desk.wall(), guests: desk.guests.map { ($0.machine.name, $0.firewall) }) }
        #expect(uses().users(ofGroup: "web") == ["home-lab"])
        #expect(uses().users(ofName: "bureau") == ["l’ensemble amis", "home-lab"])
        #expect(uses().users(ofName: "+amis").isEmpty)
        try await link.change(.addRule(FirewallRule(macro: "HTTPS", source: "+dc/amis")), of: .group("web"), digests: .init())
        await desk.load()
        #expect(uses().users(ofName: "+amis") == ["le groupe web"])
        #expect(uses().warning([]) == nil)
        // Under another name, the rules that insert it follow.
        try await link.renameSecurityGroup("web", to: "sites", comment: "")
        #expect(try await link.firewall(of: .machine(machine)).rules.contains { $0.action == "sites" })
    }
}

struct JournalTests {
    private func entry(_ id: Int, from source: String = "192.168.1.50", port: Int? = 22, chain: String = "PVEFW-HOST-IN", isByPolicy: Bool = true) -> FirewallLogEntry {
        FirewallLogEntry(
            id: id, date: Date(timeIntervalSince1970: Double(id)), chain: chain, action: "DROP", isByPolicy: isByPolicy, source: source, destination: "192.168.1.125",
            transport: port == nil ? "icmp" : "tcp", destinationPort: port
        )
    }

    @Test func `whoever tries the same door again is one line, the latest first`() {
        let lines = WallJournalLine.gathered([entry(1), entry(2, port: 8080), entry(3), entry(4, from: "192.168.1.9")])
        #expect(lines.map(\.count) == [1, 2, 1])
        #expect(lines.map { $0.sentence(naming: ["192.168.1.50": "home-lab"]) } == ["SSH depuis 192.168.1.9", "SSH depuis home-lab", "TCP 8080 depuis home-lab"])
    }

    @Test func `a line gives the rule that lets it in`() {
        #expect(WallJournalLine.gathered([entry(1)])[0].remedy == FirewallRule(macro: "SSH", source: "192.168.1.50"))
        #expect(WallJournalLine.gathered([entry(1, port: 8080)])[0].remedy == FirewallRule(transport: "tcp", source: "192.168.1.50", destinationPort: "8080"))
        #expect(WallJournalLine.gathered([entry(1, port: nil)])[0].remedy == FirewallRule(macro: "Ping", source: "192.168.1.50"))
        let out = WallJournalLine.gathered([entry(1, chain: "veth109i0-OUT")])[0]
        #expect(out.remedy == FirewallRule(direction: .outgoing, macro: "SSH", destination: "192.168.1.125"))
    }

    @Test func `the rule that turned it away is said, when there is one`() {
        let rules = [FirewallRule(macro: "HTTPS"), FirewallRule(id: 1, action: "DROP", source: "192.168.1.0/24", card: "net1")]
        func reason(_ entry: FirewallLogEntry) -> String? { WallJournalLine.gathered([entry])[0].reason(among: rules, with: [], knowing: AddressBook()) }
        #expect(reason(entry(1)) == "Aucune règle n’en parle")
        #expect(reason(entry(1, chain: "veth109i1-IN", isByPolicy: false)) == "Règle «\u{00A0}Ignorer tout depuis 192.168.1.0/24\u{00A0}»")
        #expect(reason(entry(1, chain: "veth109i0-IN", isByPolicy: false)) == nil)
    }
}
