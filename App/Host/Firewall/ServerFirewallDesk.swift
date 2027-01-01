import Observation
import ProxmoxKit
import SwiftUI

/// The firewall of the whole server and that of one of its hosts, watched so that nobody shuts himself out.
@Observable
final class ServerFirewallDesk {
    /// Of every host, with the names and the groups all rules can use.
    let whole: FirewallDesk
    let own: FirewallDesk
    let supplies: RuleSupplies
    private(set) var guests: [Guest] = []
    /// Until every machine has answered, nobody can say who uses what.
    private(set) var knowsEveryGuest = false
    /// What is being done that takes a moment.
    private(set) var work: String?
    /// Why the firewall is not up although it was asked for.
    var setback: String?

    /// A machine, and what its own firewall lets in.
    nonisolated struct Guest: Identifiable, Sendable {
        let machine: Machine
        let firewall: Firewall
        /// Its firewall is on, and one of its cards is behind it.
        let isFiltered: Bool

        var id: Machine.ID { machine.id }
    }

    private var way: WayIn?
    private var addresses: [Node.ID: String] = [:]
    private var groupDesks: [SecurityGroup.ID: FirewallDesk] = [:]
    private let session: ServerSession
    private let node: Node.ID

    init(_ session: ServerSession, node: Node.ID) {
        (self.session, self.node) = (session, node)
        let link = session.link.parts.firewall
        (whole, own, supplies) = (FirewallDesk(place: .datacenter, link: link), FirewallDesk(place: .host(node), link: link), RuleSupplies(link: link))
        whole.watch = watch { $0.wall(whole: $1) }
        own.watch = watch { $0.wall(own: $1) }
        own.watch.doorElsewhere = { [weak self] in self?.commonDoor(before: $0) }
    }

    private var link: any ServerFirewallLink { session.link.parts.firewall }
    private var nodes: [Node.ID] { session.snapshot?.nodes.filter(\.isOnline).map(\.id) ?? [node] }

    func load() async {
        async let (whole, own, supplies): (Void, Void, Void) = (whole.state.load(), own.state.load(), supplies.load())
        async let addresses = try? link.hostAddresses()
        async let way = link.wayIn()
        if let addresses = await addresses { self.addresses = addresses }
        if let way = await way { self.way = way }
        _ = await (whole, own, supplies)
        for desk in groupDesks.values { await desk.state.load() }
        await loadGuests()
    }

    /// Those that have a firewall that counts, and those whose rules use what the server shares.
    private func loadGuests() async {
        let machines = session.snapshot?.machines ?? []
        var found: [Guest] = []
        await withTaskGroup { group in
            for machine in machines {
                group.addTask { [link, server = session.link] () -> Guest? in
                    guard let firewall = try? await link.firewall(of: .machine(machine)) else { return nil }
                    var isFiltered = firewall.options[.firewallIsOn]
                    if isFiltered, let setup = try? await server.setup(of: machine) { isFiltered = setup.current.networkCards(in: machine.kind).contains(where: \.hasFirewall) }
                    return Guest(machine: machine, firewall: firewall, isFiltered: isFiltered)
                }
            }
            for await guest in group { if let guest { found.append(guest) } }
        }
        if !Task.isCancelled { (guests, knowsEveryGuest) = (found.sorted { $0.id < $1.id }, found.count == machines.count) }
    }

    // What stands in front of the host

    /// As it is, or as it would be with something else in place of one of its parts.
    func wall(whole: Firewall? = nil, own: Firewall? = nil, groups: [SecurityGroup]? = nil) -> HostWall {
        HostWall(whole: whole ?? self.whole.firewall, own: own ?? self.own.firewall, groups: groups ?? self.groups, localNetwork: localNetwork)
    }

    var doorstep: Doorstep { Doorstep(way, localNetwork: localNetwork) }

    /// Whether a new connection from this Mac would get to the pages of the server.
    func openness(of wall: HostWall) -> Guess { wall.lets(doorstep.arrival(at: .pages)) }

    /// That of the card that holds the address the host goes by, as Proxmox finds it.
    private var localNetwork: AddressRange? {
        let networks = (session.offers[node]?.bridges ?? []).compactMap { $0.address.flatMap { try? AddressRange($0) } }
        guard let address = addresses[node].flatMap({ try? AddressRange($0) }) else { return networks.first }
        return networks.first { $0.contains(address) }
    }

    /// - Parameter wall: what stands there with something else in place of what is watched.
    private func watch(_ wall: @escaping (ServerFirewallDesk, Firewall) -> HostWall) -> FirewallDesk.Watch {
        .init(
            openness: { [weak self] firewall in self.map { $0.openness(of: wall($0, firewall)) } ?? .yes },
            rescue: { [weak self] firewall in self.flatMap { Opening.advised(at: $0.doorstep, through: wall($0, firewall)).rule } }
        )
    }

    /// The door of this Mac is written for all the hosts, unless a rule of this one stands in front of it.
    private func commonDoor(before own: Firewall) -> (() async -> Bool)? {
        guard let rule = Opening.advised(at: doorstep, through: wall(own: own)).rule, openness(of: wall(whole: whole.firewall.applying(.addRule(rule)), own: own)) == .yes else { return nil }
        return { [whole] in
            whole.ask(.addRule(rule))
            await whole.state.sending?.value
            return whole.state.refusal == nil
        }
    }

    // Groups

    /// With the changes that are on their way.
    var groups: [SecurityGroup] {
        (supplies.groups.value ?? []).map { group in
            groupDesks[group.id]?.state.value.map { SecurityGroup(name: group.name, comment: group.comment, rules: $0.rules) } ?? group
        }
    }

    /// The rules of a group, made ready to be changed.
    func open(_ group: SecurityGroup.ID) {
        guard groupDesks[group] == nil else { return }
        let desk = FirewallDesk(place: .group(group), link: link)
        desk.watch = watch { server, firewall in
            server.wall(groups: server.groups.map { $0.id == group ? SecurityGroup(name: group, comment: $0.comment, rules: firewall.rules) : $0 })
        }
        groupDesks[group] = desk
        Task { await desk.state.load() }
    }

    func desk(for group: SecurityGroup.ID) -> FirewallDesk? { groupDesks[group] }

    /// Whether this Mac only comes in thanks to it.
    func isDoor(_ group: SecurityGroup.ID) -> Bool { openness(of: wall(groups: groups.filter { $0.id != group })) < openness(of: wall()) }

    /// For what is done at once and shows once it has been read again.
    func ask(_ request: @escaping (any ServerFirewallLink) async throws(ProxmoxError) -> Void) {
        setback = nil
        Task {
            do throws(ProxmoxError) { try await request(link) } catch { withAnimation(Motion.state) { setback = error.explanation } }
            groupDesks = [:]
            await load()
        }
    }

    // The switch of everything

    /// Whether Proxmox takes it down again by itself after a minute. The firewall made with nftables does not.
    var canRehearse: Bool { !own.firewall.options[.usesNftables] }

    /// Up for a minute first: Proxmox takes it down again by itself unless this Mac has come in by then.
    func raise(letting opening: Opening, filteringHosts: Bool) {
        guard work == nil else { return }
        (work, setback) = ("Essai du pare-feu", nil)
        Task {
            do throws(ProxmoxError) {
                try await prepare(opening, filteringHosts: filteringHosts)
                let outcome = try await link.raiseFirewall(watchedBy: nodes, isRehearsed: canRehearse)
                setback = Self.words(for: outcome)
            } catch { setback = error.explanation }
            work = nil
            await load()
        }
    }

    /// Before it goes up, so that the door is never shut.
    private func prepare(_ opening: Opening, filteringHosts: Bool) async throws(ProxmoxError) {
        if own.firewall.options[.hostIsFiltered] != filteringHosts {
            let change = own.setting(.hostIsFiltered, to: filteringHosts)
            for node in nodes { try await link.change(change, of: .host(node), digests: .init()) }
        }
        if filteringHosts, let rule = opening.rule { try await link.change(.addRule(rule), of: .datacenter, digests: .init()) }
    }

    private static func words(for outcome: FirewallRaising) -> String? {
        switch outcome {
        case .isUp: nil
        case .shutUsOut: "Le serveur ne répondait plus à ce Mac\u{00A0}: le pare-feu s’est éteint de lui-même."
        case .isUnwatched(let node): "Le service pve-firewall est arrêté sur \(node)\u{00A0}: sans lui, rien ne rouvrirait la porte. Le pare-feu est resté éteint."
        }
    }
}
