import ProxmoxKit
import SwiftUI

/// The firewall of the whole server, that of each host, and what machines share.
struct ServerFirewallPage: View {
    let host: Host
    @State private var desk: ServerFirewallDesk
    @State private var writing: Writing?
    @State private var isRaising = false
    @Environment(\.appearsActive) private var isInFront

    /// A rule being written, and the list it goes to.
    private struct Writing: Identifiable {
        let id = UUID()
        let draft: RuleDraft
        let desk: FirewallDesk
    }

    init(host: Host) {
        self.host = host
        _desk = State(initialValue: ServerFirewallDesk(host.session, node: host.id))
    }

    var body: some View {
        HostFrame(section: .firewall, host: host, state: desk.work.map { ("\($0)…", Theme.accent) }) {
            EmptyView()
        } blocks: {
            if let setback = desk.setback { RefusalNotice(reason: setback) { desk.setback = nil } }
            switch (desk.whole.state.reading, desk.own.state.reading) {
            case (.failed(let reason), _), (_, .failed(let reason)): FailedReading(title: "Pare-feu", reason: reason) { await desk.load() }
            case (.ready, .ready): board
            default: Color.clear.frame(height: 1)
            }
        }
        // Somebody may have changed it from the browser.
        .task(id: isInFront) { await desk.load() }
        .sheet(isPresented: $isRaising) { RaiseSheet(desk: desk, host: host.id) }
        .sheet(item: $writing) { writing in
            RuleEditor(writing.draft, context: context(for: writing.desk)) { rule in writing.desk.ask(writing.draft.place == nil ? .addRule(rule) : .replaceRule(rule)) }
        }
        .modifier(DoorWatch(desk: desk, watched: desk.whole))
        .modifier(DoorWatch(desk: desk, watched: desk.own))
    }

    @ViewBuilder private var board: some View {
        let (wall, whole, own) = (desk.wall(), desk.whole, desk.own)
        let isAlone = own.firewall.rules.isEmpty && host.snapshot.nodes.count == 1
        let uses = SharedUses(host: host.id, wall: wall, guests: desk.guests.map { ($0.machine.name, $0.firewall) }, isWhole: desk.knowsEveryGuest)
        ForEach([whole, own], id: \.place) { desk in DeskRefusal(desk: desk) { write($0, in: desk) } }
        ServerProtectionTiles(desk: desk) { isRaising = true }
        notice(about: wall)
        if !isAlone { rules(of: own, title: "Règles propres à \(host.id)", nothing: ("list.bullet", "Aucune règle")) }
        rules(
            of: whole, title: isAlone ? "Règles" : "Règles communes",
            nothing: wall.isUp && isAlone && whole.firewall.isClosed ? ("lock", "Seul le réseau local entre dans \(host.id)") : ("list.bullet", "Aucune règle"),
            elsewhere: isAlone ? ("Règle propre à \(host.id)…", { write(RuleDraft(), in: own) }) : nil
        )
        SecurityGroupsBlock(desk: desk, uses: uses, context: context(for: nil)) { write($0, in: $1) }
        SavedAddressesBlock(desk: whole, use: { uses.warning(uses.users(ofName: $0)) }, place: { SharedUses.place(uses.users(ofName: $0)) }, meaning: \.meaning)
        if wall.isUp {
            JournalBlock(desk: own, link: host.link.firewall, rules: wall.rules, context: context(for: whole), names: names) { write($0, in: whole) }
        }
        ServerFirewallOptionsBlock(desk: desk, version: host.session.version)
    }

    private func write(_ draft: RuleDraft, in desk: FirewallDesk) { writing = Writing(draft: draft, desk: desk) }

    private func rules(of list: FirewallDesk, title: String, nothing: (String, String), elsewhere: (String, () -> Void)? = nil) -> some View {
        RulesBlock(
            desk: list, context: context(for: list), title: title, nothing: nothing, starters: ["SSH", "Ping"].map(Service.named),
            isMain: desk.wall().isUp && list === desk.whole, elsewhere: elsewhere
        ) { write($0, in: list) }
    }

    @ViewBuilder private func notice(about wall: HostWall) -> some View {
        if !desk.whole.firewall.options[.firewallIsOn] {
            HurdleNotice(symbol: "shield.slash", text: "Le pare-feu est éteint\u{00A0}: rien n’est filtré, même devant les machines") {
                Button("Allumer…") { isRaising = true }.disabled(desk.work != nil)
            }
        } else if desk.openness(of: wall) == .no, let rule = Opening.advised(at: desk.doorstep, through: wall).rule {
            HurdleNotice(symbol: "exclamationmark.shield", text: "Ce Mac ne pourrait plus revenir dans \(host.id)") {
                Button("Lui garder une porte") { desk.whole.ask(.addRule(rule)) }
            }
        }
    }

    /// - Parameter list: where the rule goes, `nil` for a group: it holds no other, and is not about a card.
    private func context(for list: FirewallDesk?) -> RuleContext {
        let isGroup = list !== desk.whole && list !== desk.own
        return RuleContext(
            services: desk.supplies.services, groups: isGroup ? nil : desk.groups, book: desk.wall().book,
            cards: isGroup ? [] : (host.session.offers[host.id]?.bridges ?? []).map { Choice($0.name, $0.name) }, localNetwork: desk.wall().trustedNetwork?.text,
            canForward: desk.own.firewall.options[.usesNftables] && host.session.version.isAtLeast("8.3")
        )
    }

    private var names: [String: String] {
        var names = host.session.namesByAddress
        if let visitor = desk.doorstep.visitor { names[visitor.text] = "ce Mac" }
        return names
    }
}

/// Asks before something shuts this Mac out of its server.
struct DoorWatch: ViewModifier {
    let desk: ServerFirewallDesk
    let watched: FirewallDesk

    func body(content: Content) -> some View {
        content.sheet(item: Bindable(watched).closing) { closing in
            let visitor = desk.doorstep.visitor
            ClosingSheet(
                closing: closing, title: visitor == nil ? "Ce Mac ne pourra peut-être plus revenir" : "Ce Mac ne pourra plus revenir",
                consequence: "Proxmox et Trame ne répondront plus \(visitor.map { "à \($0.text)" } ?? "qu’au réseau local et à ceux des règles").",
                confirmation: "Fermer quand même", rescue: "Lui garder une porte"
            )
        }
    }
}

extension AddressSet {
    /// Two names mean something to Proxmox by themselves.
    fileprivate var meaning: String? {
        switch name {
        case "management": "Toujours admis"
        case "blacklist": "Toujours refusé"
        default: nil
        }
    }
}
