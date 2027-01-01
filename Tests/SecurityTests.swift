import Foundation
import ProxmoxKit
import Testing
@testable import Trame

/// What is typed in the firewall, before it is sent.
struct FirewallTypingTests {
    @Test(arguments: [
        ("192.168.1.42", "192.168.1.42"), (" 10.0.0.1, 10.0.0.2 ", "10.0.0.1,10.0.0.2"), ("10.0.0.1 - 10.0.0.9", "10.0.0.1-10.0.0.9"),
        ("2001:DB8::1", "2001:db8::1"), ("bureau", "bureau"), ("+maison", "+maison"), ("+guest/maison", "+guest/maison"), ("dc/lan", "dc/lan"),
        // Proxmox turns down a network written from one of its machines.
        ("192.168.1.155/24", "192.168.1.0/24"), ("10.1.2.3/12", "10.0.0.0/12"), ("2001:db8::5/32", "2001:db8::/32"), ("0.0.0.0/0", "0.0.0.0/0"),
    ])
    func `an address is sent the way Proxmox writes it`(typed: String, sent: String) throws {
        #expect(try AddressText.inRule(typed) == sent)
    }

    @Test(arguments: [
        "", "192.168.1.300", "192.168.1", "01.2.3.4", "192.168.1.0/33", "192.168.1.0/", "toto.local", "10.0.0.1,", "fe80::1%en0", "a",
        "10.0.0.9-10.0.0.1", "10.0.0.1-10.0.0.9,10.0.0.20", "10.0.0.0/24-10.0.1.0/24", "10.0.0.1,2001:db8::1", "10.0.0.1-2001:db8::1",
    ])
    func `an address Proxmox would turn down is caught first`(typed: String) {
        #expect(throws: Fault.self) { try AddressText.inRule(typed) }
    }

    @Test func `a set takes one address at a time`() throws {
        #expect(try AddressText.inSet("192.168.1.10/24") == "192.168.1.0/24")
        #expect(try AddressText.inSet("bureau") == "bureau")
        #expect(throws: Fault.self) { try AddressText.inSet("10.0.0.1,10.0.0.2") }
        #expect(throws: Fault.self) { try AddressText.named("bureau") }
    }

    @Test(arguments: [("22", "22"), ("80, 443", "80,443"), ("8000:8100", "8000:8100"), ("8000 - 8100", "8000:8100"), ("ssh,http-alt", "ssh,http-alt"), ("", "")])
    func `ports are sent the way Proxmox writes them`(typed: String, sent: String) throws {
        #expect(try PortText.checked(typed) == sent)
    }

    @Test(arguments: ["65536", "8100:8000", "22a", "80,", "-1", "80 443", "1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16", "1,2,3,4,5,6,7,8,9,10,11,12,13,14,20:30"])
    func `ports Proxmox would turn down are caught first`(typed: String) {
        #expect(throws: Fault.self) { try PortText.checked(typed) }
    }

    @Test func `a name is only used once, whatever its case`() throws {
        #expect(try NameText.checked(" bureau-2 ", unlike: ["bureau"]) == "bureau-2")
        for name in ["Bureau", "2bureau", "b", "le bureau", String(repeating: "a", count: 65)] {
            #expect(throws: Fault.self) { try NameText.checked(name, unlike: ["bureau"]) }
        }
    }

    @Test func `a service is found by its name, by its use or by its port`() {
        let services = ["HTTP", "HTTPS", "PostgreSQL", "RDP", "SSH"].map(Service.named)
        #expect(services.matching("http").map(\.name) == ["HTTP", "HTTPS"])
        #expect(services.matching("bureau à distance").map(\.name) == ["RDP"])
        #expect(services.matching("5432").map(\.name) == ["PostgreSQL"])
        #expect(services.matching("54").isEmpty)
    }
}

struct FirewallRuleTests {
    @Test(arguments: [
        (FirewallRule(macro: "SSH", source: "192.168.1.0/24"), "Accepter SSH depuis 192.168.1.0/24"),
        (FirewallRule(action: "DROP"), "Ignorer tout depuis partout"),
        (FirewallRule(direction: .outgoing, action: "REJECT", macro: "SMTP"), "Refuser SMTP vers partout"),
        (FirewallRule(transport: "tcp", source: "+guest/maison", destinationPort: "80,443,8000:8100"), "Accepter TCP 80, 443 et 8000 à 8100 depuis maison"),
        (FirewallRule(transport: "udp", sourcePort: "68", destination: "10.0.0.1-10.0.0.9"), "Accepter tout UDP depuis partout (port 68) vers 10.0.0.1 à 10.0.0.9"),
        (FirewallRule(direction: .group, action: "webserver"), "Appliquer le groupe webserver"),
        // Ping alone, however it is written, must not read like all of ICMP.
        (FirewallRule(transport: "icmp"), "Accepter tout ICMP depuis partout"),
        (FirewallRule(transport: "icmp", icmpType: "echo-request"), "Accepter le ping depuis partout"),
        (FirewallRule(transport: "icmp", destinationPort: "echo-request"), "Accepter le ping depuis partout"),
        (FirewallRule(transport: "icmp", icmpType: "time-exceeded"), "Accepter ICMP time-exceeded depuis partout"),
    ])
    func `a rule reads like a sentence`(rule: FirewallRule, sentence: String) {
        #expect(RuleSentence(rule).text == sentence)
    }

    @Test(arguments: [
        FirewallRule(id: 3, action: "DROP", isOn: false, macro: "HTTPS", source: "+guest/maison", card: "net1", log: "info", comment: "Bureau"),
        FirewallRule(id: 1, direction: .outgoing, transport: "tcp", source: "10.0.0.2", sourcePort: "1024:65535", destination: "dc/lan", destinationPort: "80,443"),
        FirewallRule(id: 0, transport: "icmp", icmpType: "echo-request"), FirewallRule(id: 0, transport: "ipv6-icmp", icmpType: "packet-too-big"),
        FirewallRule(id: 0, transport: "gre"), FirewallRule(id: 0, action: "REJECT"), FirewallRule(id: 2, direction: .group, action: "webserver", card: "net0"),
    ])
    func `a rule comes out of the editor as it went in`(rule: FirewallRule) {
        #expect(RuleDraft(rule).rule == rule)
    }

    @Test func `a draft is a rule only once it makes sense`() {
        var draft = RuleDraft(.ownPorts)
        draft.ports = "80a"
        #expect(draft.rule == nil)
        draft.ports = "80"
        // Asked for somewhere, and not told where: that is not anywhere.
        draft.source = ""
        #expect(draft.rule == nil)
        draft.source = "192.168.1.7/24"
        #expect(draft.rule == FirewallRule(transport: "tcp", source: "192.168.1.0/24", destinationPort: "80"))
        draft.transport = .other
        #expect(draft.rule == nil)
        draft.otherTransport = "GRE"
        #expect(draft.rule == FirewallRule(transport: "gre", source: "192.168.1.0/24"))
        #expect(RuleDraft(.group).rule == nil)
    }

    @Test func `a ready-made service brings its own ports`() {
        var draft = RuleDraft(FirewallRule(transport: "tcp", sourcePort: "68", destinationPort: "80"))
        draft.matter = .service("SSH")
        #expect(draft.rule == FirewallRule(macro: "SSH"))
    }

    @Test func `turned around, a rule keeps who is at the other end`() {
        var draft = RuleDraft(FirewallRule(macro: "DNS", source: "192.168.1.1"))
        draft.turn(.outgoing)
        #expect(draft.rule == FirewallRule(direction: .outgoing, macro: "DNS", destination: "192.168.1.1"))
    }

    @Test(arguments: 0..<4, 0..<4)
    func `a rule lands where it is dropped`(from: Int, to: Int) {
        let names = ["SSH", "HTTP", "DNS", "Ping"]
        let firewall = Firewall(rules: names.enumerated().map { FirewallRule(id: $0.offset, macro: $0.element) })
        let moved = firewall.applying(.moveRule(from, to: to)).rules
        #expect(moved[to].macro == names[from])
        #expect(moved.map(\.id) == [0, 1, 2, 3])
        #expect(moved.compactMap(\.macro).filter { $0 != names[from] } == names.filter { $0 != names[from] })
    }

    @Test func `the other rows make room for the one that is held`() {
        let down = RowDrag(origin: 0, distance: 130, pitch: 54, count: 4)
        #expect(down.destination == 2)
        #expect((0..<4).map { down.shift(of: $0) } == [130, -54, -54, 0])
        let up = RowDrag(origin: 3, distance: -900, pitch: 54, count: 4)
        #expect(up.destination == 0)
        #expect((0..<4).map { up.shift(of: $0) } == [54, 54, 54, -162])
        #expect(RowDrag(origin: 1, distance: 20, pitch: 54, count: 4).destination == 1)
    }
}

struct FirewallReachTests {
    private static let ssh = FirewallRule(macro: "SSH")
    private static let nothing = FirewallRule(action: "DROP")

    private func firewall(_ rules: [FirewallRule], isOn: Bool = true, policy: String = "DROP") -> Firewall {
        var firewall = Firewall(options: Configuration(["enable": isOn ? "1" : "0", "policy_in": policy]), rules: rules)
        for index in rules.indices { firewall.rules[index].id = index }
        return firewall
    }

    @Test func `what gets in is what a rule accepts before another stops everything`() {
        let rules = [
            Self.ssh, FirewallRule(isOn: false, macro: "HTTP"), FirewallRule(direction: .outgoing, macro: "DNS"), FirewallRule(transport: "icmp", icmpType: "echo-request"),
            Self.nothing, FirewallRule(macro: "HTTPS"),
        ]
        let passage = Passage(.incoming, of: firewall(rules, policy: "ACCEPT"))
        #expect(passage.accepted == ["SSH", "ping"])
        #expect(passage.rest == .ignore)
        #expect(passage.summary(naming: 5) == "SSH, ping")
        #expect(passage.summary(naming: 1) == "SSH et 1 autre")
        #expect(firewall(rules).idleRules == [5])
    }

    @Test func `what is let in by default is said by what is not`() {
        #expect(Passage(.incoming, of: firewall([], policy: "ACCEPT")).summary(naming: 3) == "Tout")
        #expect(Passage(.incoming, of: firewall([FirewallRule(action: "REJECT", macro: "SMB")], policy: "ACCEPT")).summary(naming: 3) == "Tout sauf SMB")
        // All that goes somewhere goes by the name of that place.
        var games = firewall([FirewallRule(direction: .outgoing, action: "REJECT", destination: "+guest/jeux")])
        #expect(Passage(.outgoing, of: games).summary(naming: 3) == "Tout sauf jeux")
        games.rules[0].transport = "tcp"
        #expect(Passage(.outgoing, of: games).summary(naming: 3) == "Tout sauf TCP")
        #expect(Passage(.incoming, of: firewall([])).summary(naming: 3) == "Rien")
        #expect(Passage(.outgoing, of: firewall([])).summary(naming: 3) == "Tout")
    }

    @Test func `a machine is closed when nothing from outside can get in`() {
        #expect(firewall([]).isClosed)
        #expect(firewall([], policy: "REJECT").isClosed)
        #expect(firewall([FirewallRule(isOn: false, macro: "SSH")]).isClosed)
        #expect(firewall([FirewallRule(direction: .outgoing, macro: "SSH")]).isClosed)
        #expect(firewall([Self.nothing, Self.ssh]).isClosed)

        #expect(!firewall([Self.ssh]).isClosed)
        #expect(!firewall([], isOn: false).isClosed)
        #expect(!firewall([], policy: "ACCEPT").isClosed)
        // Only the cluster knows what a security group lets in.
        #expect(!firewall([FirewallRule(direction: .group, action: "webserver")]).isClosed)
    }

    private func card(_ id: String, _ hasFirewall: Bool) -> NetworkCard {
        NetworkCard(id: id, name: "virtio", hardwareAddress: nil, bridge: "vmbr0", vlan: nil, hasFirewall: hasFirewall, assignedAddress: nil)
    }

    @Test func `there is one thing to do at a time before the rules count`() {
        let (inside, outside) = (card("net0", true), card("net0", false))
        #expect(Hurdle(firewall([], isOn: false), now: [inside], next: [inside]) == .nothingSet)
        #expect(Hurdle(firewall([Self.ssh], isOn: false), now: [inside], next: [inside]) == .isOff)
        #expect(Hurdle(firewall([Self.ssh]), now: [outside], next: [outside]) == .noCardBehind("net0"))
        #expect(Hurdle(firewall([Self.ssh]), now: [], next: []) == .noCard)
        #expect(Hurdle(firewall([Self.ssh]), now: [inside], next: [inside]) == nil)
        // Changed and not applied, or not read yet.
        #expect(Hurdle(firewall([Self.ssh]), now: [outside], next: [inside]) == nil)
        #expect(Hurdle(firewall([Self.ssh]), now: nil, next: []) == nil)
    }

    @Test func `nothing is protected while the datacenter filters nothing, and it is said last`() {
        func firewall(datacenterIsOn: Bool?) -> Firewall {
            Firewall(options: Configuration(["enable": "1"]), rules: [Self.ssh], datacenterIsOn: datacenterIsOn)
        }
        let (inside, outside) = (card("net0", true), card("net0", false))
        #expect(Protection(firewall(datacenterIsOn: false), on: [inside]) == .powerless)
        #expect(Hurdle(firewall(datacenterIsOn: false), now: [inside], next: [inside]) == .datacenterIsOff)
        #expect(Hurdle(firewall(datacenterIsOn: false), now: [outside], next: [outside]) == .noCardBehind("net0"))
        #expect(Protection(firewall(datacenterIsOn: nil), on: [inside]) == .full)
        #expect(Hurdle(firewall(datacenterIsOn: true), now: [inside], next: [inside]) == nil)
    }

    @Test func `a firewall only protects the cards that go through it`() {
        let (inside, outside) = (card("net0", true), card("net1", false))
        #expect(Protection(firewall([Self.ssh], isOn: false), on: [inside]) == .off)
        #expect(Protection(firewall([Self.ssh]), on: [outside]) == .powerless)
        #expect(Protection(firewall([Self.ssh]), on: []) == .powerless)
        #expect(Protection(firewall([Self.ssh]), on: [inside, outside]) == .partial(["net1"]))
        #expect(Protection(firewall([Self.ssh]), on: [inside]) == .full)
        #expect(Protection(firewall([], policy: "ACCEPT"), on: [inside]) == .open)
    }

    @Test func `an address set changes by what differs`() {
        let set = AddressSet(name: "maison", entries: [.init(address: "10.0.0.1"), .init(address: "10.0.0.2")])
        #expect(set.changes(toHold: set.entries).isEmpty)
        // Taken out first: Proxmox refuses the same address twice.
        #expect(set.changes(toHold: [.init(address: "10.0.0.1"), .init(address: "10.0.0.2", isExcluded: true)]) == [
            .removeAddress("10.0.0.2", from: "maison"), .addAddress(.init(address: "10.0.0.2", isExcluded: true), to: "maison"),
        ])
    }

    @Test func `the rules that use a name are found, however Proxmox writes it`() {
        let rules = firewall([FirewallRule(source: "guest/bureau"), FirewallRule(destination: "Bureau"), FirewallRule(source: "+bureau"), Self.ssh])
        #expect(rules.rules(using: "bureau").map(\.id) == [0, 1])
        #expect(rules.rules(using: "+bureau").map(\.id) == [2])
    }

    @Test func `a rule that uses a name nobody knows is noticed`() {
        let own = Firewall(aliases: [FirewallAlias(name: "bureau", address: "192.168.1.42")], addressSets: [AddressSet(name: "maison", entries: [])])
        let known = AddressBook(own: own, shared: Firewall(aliases: [FirewallAlias(name: "lan", address: "192.168.1.0/24")]))
        for rule in [FirewallRule(source: "guest/bureau", destination: "+maison"), FirewallRule(source: "192.168.1.0/24"), FirewallRule(source: "dc/lan"), FirewallRule(source: "lan")] {
            #expect(known.namesMissing(in: rule).isEmpty)
        }
        #expect(known.namesMissing(in: FirewallRule(source: "maison")) == ["maison"])
        #expect(known.namesMissing(in: FirewallRule(source: "+guest/vpn")) == ["vpn"])
        #expect(known.namesMissing(in: FirewallRule(source: "dc/bureau")) == ["bureau"])
    }

    @Test func `a name is written the same way whoever wrote it`() {
        let bureau = FirewallAlias(name: "bureau", address: "192.168.1.42")
        let book = AddressBook(own: Firewall(aliases: [bureau]), shared: Firewall(aliases: [bureau, FirewallAlias(name: "lan", address: "192.168.1.0/24")]))
        #expect(["bureau", "guest/bureau", "dc/bureau", "lan", "dc/lan", "192.168.1.1", "ailleurs"].map(book.spelled) == ["bureau", "bureau", "dc/bureau", "dc/lan", "dc/lan", "192.168.1.1", "ailleurs"])
    }
}

@Suite(.timeLimit(.minutes(1)))
struct FirewallDeskTests {
    private let link = GuardedFirewall()
    private let desk: FirewallDesk

    init() { desk = FirewallDesk(place: .machine(.sample(id: 109)), link: link, watch: .init(rescue: { _ in FirewallRule(macro: "SSH") })) }

    private func answer() async { await desk.state.sending?.value }

    @Test func `a change shows before the server has answered, then stays`() async {
        await link.start(with: Firewall(rules: [FirewallRule(macro: "SSH")]))
        await desk.state.load()
        desk.ask(.addRule(FirewallRule(macro: "HTTPS")))
        #expect(desk.firewall.rules.map(\.macro) == ["HTTPS", "SSH"])
        #expect(await link.firewall.rules.count == 1)
        await answer()
        #expect(await link.firewall.rules.map(\.macro) == ["HTTPS", "SSH"])
        #expect(desk.firewall.rules.map(\.id) == [0, 1])
    }

    @Test func `what is refused goes away, with what counted on it`() async {
        await link.start(with: Firewall(rules: [FirewallRule(macro: "SSH")]))
        await desk.state.load()
        await link.refuse(with: .rejected("no such alias 'bureua'"))
        desk.ask(.addRule(FirewallRule(macro: "HTTPS", source: "bureua")))
        desk.ask(.removeRule(1))
        await answer()
        #expect(desk.state.refusal?.reason == "no such alias 'bureua'")
        #expect(desk.state.refusal?.change == .addRule(FirewallRule(macro: "HTTPS", source: "bureua")))
        #expect(await link.asked.count == 1)
        #expect(desk.firewall.rules.map(\.macro) == ["SSH"])
    }

    @Test func `somebody else was faster: said plainly, and read again`() async {
        await link.start(with: Firewall(rules: [FirewallRule(macro: "SSH"), FirewallRule(id: 1, macro: "HTTPS")]))
        await desk.state.load()
        await link.refuse(with: .rejected("detected modified configuration - file changed by other user? Try again."))
        await link.start(with: Firewall(rules: [FirewallRule(macro: "DNS"), FirewallRule(id: 1, macro: "SSH"), FirewallRule(id: 2, macro: "HTTPS")]))
        desk.ask(.removeRule(1))
        await answer()
        #expect(desk.state.refusal?.reason.hasPrefix("Quelqu’un d’autre vient de changer") == true)
        #expect(desk.firewall.rules.map(\.macro) == ["DNS", "SSH", "HTTPS"])
    }

    /// The digests are fresh by then, and Proxmox would let it through.
    @Test func `a change waiting for another does not reach a rule that has moved`() async {
        await link.start(with: Firewall(rules: [FirewallRule(macro: "SSH"), FirewallRule(id: 1, macro: "HTTPS")]))
        await desk.state.load()
        await link.slipIn(FirewallRule(macro: "DNS"))
        desk.ask(.options(ConfigurationChange(from: Configuration(), to: Configuration(["ndp": "0"]))))
        desk.ask(.replaceRule(FirewallRule(id: 0, isOn: false, macro: "SSH")))
        await answer()
        #expect(await link.firewall.rules.map(\.macro) == ["DNS", "SSH", "HTTPS"])
        #expect(await link.firewall.rules.map(\.isOn) == [true, true, true])
        #expect(desk.state.refusal != nil)
    }

    @Test func `closing the machine to everybody is asked first`() async {
        await link.start(with: Firewall())
        await desk.state.load()
        desk.binding(.firewallIsOn).wrappedValue = true
        #expect(desk.closing?.letIn != nil)
        #expect(!desk.firewall.options[.firewallIsOn])
        desk.closing?.proceed()
        #expect(desk.firewall.options[.firewallIsOn])
        // Already closed: nothing more to warn about.
        desk.closing = nil
        desk.ask(.addRule(FirewallRule(action: "DROP")))
        #expect(desk.closing == nil)
    }

    @Test func `turning off the last rule that lets somebody in is asked first`() async {
        await link.start(with: Firewall(options: Configuration(["enable": "1"]), rules: [FirewallRule(macro: "SSH")]))
        await desk.state.load()
        desk.ask(.replaceRule(FirewallRule(isOn: false, macro: "SSH")))
        // Letting SSH in would come down to doing nothing.
        #expect(desk.closing != nil && desk.closing?.letIn == nil)
        #expect(desk.firewall.rules[0].isOn)
    }

    @Test func `a door is left open, and the rest is done to the rules it was meant for`() async {
        await link.start(with: Firewall(options: Configuration(["enable": "1"]), rules: [FirewallRule(macro: "HTTPS"), FirewallRule(id: 1, isOn: false, macro: "DNS")]))
        await desk.state.load()
        desk.ask(.removeRule(0))
        desk.closing?.letIn?()
        await answer()
        #expect(await link.firewall.rules.map(\.macro) == ["SSH", "DNS"])
    }

    @Test func `DHCP goes through unless it is written that it does not`() async {
        await link.start(with: Firewall())
        await desk.state.load()
        #expect(desk.binding(.allowsDHCP).wrappedValue)
        desk.binding(.allowsDHCP).wrappedValue = false
        await answer()
        #expect(await link.firewall.options["dhcp"] == "0")
        desk.binding(.allowsDHCP).wrappedValue = true
        await answer()
        #expect(await link.firewall.options["dhcp"] == nil)
    }
}

struct AccessTests {
    private static let use = ["VM.Audit", "VM.Backup", "VM.Config.CDROM", "VM.Config.Cloudinit", "VM.Console", "VM.PowerMgmt"]
    private static let administer = use + ["VM.Allocate", "VM.Clone", "VM.Migrate"] + ["CPU", "Memory", "Disk", "Network", "HWType", "Options"].map { "VM.Config.\($0)" }
    private static let roles = [
        AccessRole(name: "Administrator", privileges: administer + ["Permissions.Modify", "Sys.Audit"]), AccessRole(name: "NoAccess", privileges: []),
        AccessRole(name: "PVEAdmin", privileges: administer + ["Sys.Audit"]), AccessRole(name: "PVEAuditor", privileges: ["VM.Audit", "Sys.Audit"]),
        AccessRole(name: "PVEDatastoreUser", privileges: ["Datastore.Audit"]), AccessRole(name: "PVEVMAdmin", privileges: administer), AccessRole(name: "PVEVMUser", privileges: use),
        AccessRole(name: "Sauvegardes", privileges: ["VM.Audit", "VM.Backup"]),
    ]

    @Test(arguments: [
        ("PVEAuditor", "Voir", "Voir son état et ses réglages"),
        ("Sauvegardes", "Sauvegarder et restaurer", "Sauvegarder et restaurer, voir son état et ses réglages"),
        ("PVEVMUser", "Utiliser", "Sauvegarder et restaurer, démarrer et arrêter, ouvrir la console, changer le CD, régler cloud-init"),
        ("PVEVMAdmin", "Administrer", "Tout, sauf donner des accès"),
        ("Administrator", "Tout contrôler", "Tout, y compris donner des accès"),
        ("NoAccess", "Aucun accès", "Annule tout autre accès à cette machine"),
    ])
    func `a role is said by what it allows`(name: String, title: String, detail: String) throws {
        let role = try #require(Self.roles.first { $0.name == name })
        let meaning = RoleMeaning(role, among: Self.roles)
        #expect(meaning.title == title)
        #expect(meaning.detail == detail)
    }

    @Test func `a privilege nobody here knows is still shown`() {
        let role = AccessRole(name: "Demain", privileges: ["VM.Audit", "VM.Teleport"])
        #expect(RoleMeaning(role, among: Self.roles + [role]).detail == "Voir son état et ses réglages, VM.Teleport")
    }

    @Test func `roles come from the least to the most, each effect once`() {
        let offered = Self.roles.forMachines
        #expect(offered.main.map(\.name) == ["PVEAuditor", "Sauvegardes", "PVEVMUser", "PVEVMAdmin", "Administrator", "NoAccess"])
        #expect(offered.others.map(\.name) == ["PVEAdmin"])
    }

    @Test func `holders are told apart`() {
        #expect(AccessHolder.user("louis.martin@pve").initials == "LM")
        #expect(AccessHolder.user("camille@pam").initials == "CA")
        #expect(AccessHolder.token("root@pam!sauvegarde").title == "sauvegarde")
        #expect(AccessHolder.token("root@pam!sauvegarde").detail == "Jeton d’API de root@pam")
        #expect(AccessHolder.group("famille").initials == nil)
    }

    @Test func `a role given here replaces what comes from above, except from a pool`() {
        let machine = Machine.sample(id: 109)
        let camille = AccessHolder.user("camille@pve")
        let above = ["/", "/pool/lab"].map { AccessGrant(path: $0, holder: camille, role: "PVEVMAdmin", reachesBelow: true) }
        let other = AccessGrant(path: "/vms", holder: .group("famille"), role: "PVEAuditor", reachesBelow: true)
        let grants = (above + [other]).applying(.give("PVEVMUser", camille), on: machine)
        #expect(grants.map(\.path) == ["/vms/109", "/pool/lab", "/vms"])
        #expect(grants.applying(.revoke(grants[0]), on: machine).map(\.path) == ["/pool/lab", "/vms"])
    }

    @Test func `a role is changed without a moment without any`() async {
        let link = GuardedLink()
        let old = AccessGrant(path: "/vms/109", holder: .user("camille@pve"), role: "PVEVMUser", reachesBelow: true)
        await link.start(with: [old])
        let desk = AccessDesk(machine: .sample(id: 109), link: link)
        await desk.load()
        desk.replace(old, with: "PVEVMAdmin")
        #expect(desk.state.value?.map(\.role) == ["PVEVMAdmin"])
        await desk.state.sending?.value
        #expect(await link.steps == ["give PVEVMAdmin", "revoke PVEVMUser"])
        #expect(desk.state.value?.map(\.role) == ["PVEVMAdmin"])
    }

    @Test func `not being allowed to see who has access is not nobody`() async {
        let link = GuardedLink()
        await link.refuse(with: .forbidden("Permission check failed (/access, Sys.Audit)"))
        let desk = AccessDesk(machine: .sample(id: 109), link: link)
        await desk.load()
        guard case .failed(let reason) = desk.state.reading else {
            Issue.record("expected the reading to have failed")
            return
        }
        #expect(reason == "Droit manquant : Permission check failed (/access, Sys.Audit)")
    }
}

/// A server that only knows about one firewall, and does what it is told.
private actor GuardedFirewall: ServerFirewallLink {
    private(set) var firewall = Firewall()
    private(set) var asked: [FirewallChange] = []
    private var refusal: ProxmoxError?
    private var intruder: FirewallRule?

    func start(with firewall: Firewall) { self.firewall = firewall }
    /// The next thing it is asked.
    func refuse(with error: ProxmoxError) { refusal = error }
    /// Somebody else adds a rule right after the next change.
    func slipIn(_ rule: FirewallRule) { intruder = rule }

    func firewall(of place: FirewallPlace) -> Firewall { firewall }
    func change(_ change: FirewallChange, of place: FirewallPlace, digests: Firewall.Digests) throws(ProxmoxError) {
        asked.append(change)
        if let refusal {
            self.refusal = nil
            throw refusal
        }
        firewall = firewall.applying(change)
        if let intruder { firewall = firewall.applying(.addRule(intruder)) }
        intruder = nil
    }

    func firewallLog(of place: FirewallPlace, after line: Int?) -> FirewallLog { FirewallLog(entries: [], end: 0) }
    func firewallMacros() -> [FirewallMacro] { [] }
    func securityGroups() -> [SecurityGroup] { [] }
    func addSecurityGroup(_ name: String, comment: String) {}
    func renameSecurityGroup(_ old: String, to name: String, comment: String) {}
    func removeSecurityGroup(_ name: String) {}
    func wayIn() -> WayIn? { nil }
    func hostAddresses() -> [Node.ID: String] { [:] }
    func raiseFirewall(watchedBy nodes: [Node.ID], isRehearsed: Bool) -> FirewallRaising { .isUp }
}

/// A server that only knows about the rights on one machine, and does what it is told.
private actor GuardedLink: ServerLink {
    func terminal(of machine: Machine) throws(ProxmoxError) -> any TerminalLine { throw .rejected("not scripted") }
    func screen(of machine: Machine) throws(ProxmoxError) -> any ScreenLine { throw .rejected("not scripted") }
    nonisolated let recordedAt: Date? = nil
    private(set) var steps: [String] = []
    private var grants: [AccessGrant] = []
    private var refusal: ProxmoxError?

    func start(with grants: [AccessGrant]) { self.grants = grants }
    /// The next thing it is asked.
    func refuse(with error: ProxmoxError) { refusal = error }

    private func refuseOnce() throws(ProxmoxError) {
        if let refusal {
            self.refusal = nil
            throw refusal
        }
    }

    func firewallMacros() -> [FirewallMacro] { [] }

    func grants(on machine: Machine) throws(ProxmoxError) -> [AccessGrant] {
        try refuseOnce()
        return grants
    }
    func give(_ role: String, to holder: AccessHolder, on machine: Machine) {
        steps.append("give \(role)")
        grants = grants.applying(.give(role, holder), on: machine)
    }
    func revoke(_ grant: AccessGrant) {
        steps.append("revoke \(grant.role)")
        grants.removeAll { $0 == grant }
    }
    func accessDirectory() -> AccessDirectory { AccessDirectory(holders: [], roles: []) }

    private static let unknown = ProxmoxError.rejected("not scripted")

    func snapshot() throws(ProxmoxError) -> ClusterSnapshot { throw Self.unknown }
    func details(of node: Node.ID) throws(ProxmoxError) -> NodeDetails { throw Self.unknown }
    func offer(of node: Node.ID) throws(ProxmoxError) -> HostOffer { throw Self.unknown }
    func nextMachineID() throws(ProxmoxError) -> Machine.ID { throw Self.unknown }
    func setup(of machine: Machine) throws(ProxmoxError) -> MachineSetup { throw Self.unknown }
    func apply(_ change: ConfigurationChange, to machine: Machine, digest: String) throws(ProxmoxError) -> TaskID? { throw Self.unknown }
    func regenerateCloudInit(of machine: Machine) throws(ProxmoxError) { throw Self.unknown }
    func addresses(of machine: Machine) throws(ProxmoxError) -> [String] { throw Self.unknown }
    func history(of machine: Machine, over span: HistorySpan) throws(ProxmoxError) -> [UsageSample] { throw Self.unknown }
    func launch(_ job: MachineJob, on machine: Machine) throws(ProxmoxError) -> TaskID { throw Self.unknown }
    func snapshots(of machine: Machine) throws(ProxmoxError) -> [Snapshot] { throw Self.unknown }
    func write(notes: String, on snapshot: Snapshot.ID, of machine: Machine) throws(ProxmoxError) { throw Self.unknown }
    func volumes(on storage: Storage) throws(ProxmoxError) -> [Volume] { throw Self.unknown }
    func notes(on volume: Volume.ID, of storage: Storage) throws(ProxmoxError) -> String { throw Self.unknown }
    func write(notes: String, on volume: Volume.ID, of storage: Storage) throws(ProxmoxError) { throw Self.unknown }
    func protect(_ volume: Volume.ID, _ isProtected: Bool, on storage: Storage) throws(ProxmoxError) { throw Self.unknown }
    func configuration(in backup: Volume.ID, on node: Node.ID) throws(ProxmoxError) -> String { throw Self.unknown }
    func delete(_ volume: Volume.ID, from storage: Storage) throws(ProxmoxError) -> TaskID { throw Self.unknown }
    func tasks(of machine: Machine) throws(ProxmoxError) -> [TaskRecord] { throw Self.unknown }
    func recentTasks() throws(ProxmoxError) -> [TaskRecord] { throw Self.unknown }
    func log(of task: TaskID) throws(ProxmoxError) -> [String] { throw Self.unknown }
    func outcome(of task: TaskID) throws(ProxmoxError) -> TaskOutcome { throw Self.unknown }
}
