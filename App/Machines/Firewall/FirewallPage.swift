import ProxmoxKit
import SwiftUI

/// Who can reach the machine, and what it can reach.
struct FirewallPage: View, OptionHolder {
    let session: ServerSession
    let machine: Machine
    let file: MachineFile

    static func entries(for kind: Machine.Kind) -> [OptionEntry] { FirewallOption.all }

    var body: some View {
        // Nothing of one machine may show under the name of another.
        FirewallBoard(session: session, machine: machine, file: file)
            .id("\(machine.node)/\(machine.id)")
    }
}

private struct FirewallBoard: View {
    let session: ServerSession
    let machine: Machine
    let file: MachineFile
    @State private var desk: FirewallDesk
    /// That of the whole server, for the names every rule can use.
    @State private var server: FirewallDesk
    @State private var supplies: RuleSupplies
    @State private var writing: Writing?
    @Environment(\.appearsActive) private var isInFront
    @Environment(Navigator.self) private var navigator

    private struct Writing: Identifiable {
        let id = UUID()
        let draft: RuleDraft
        /// Chosen before it was opened, and added with it.
        var companions: [FirewallRule] = []
    }

    init(session: ServerSession, machine: Machine, file: MachineFile) {
        (self.session, self.machine, self.file) = (session, machine, file)
        let link = session.link.parts.firewall
        _desk = State(initialValue: FirewallDesk(place: .machine(machine), link: link, watch: .init(rescue: { _ in FirewallRule(macro: Self.door(of: file).name) })))
        _server = State(initialValue: FirewallDesk(place: .datacenter, link: link))
        _supplies = State(initialValue: RuleSupplies(link: link))
    }

    /// What makes a reading worth doing again: a restored backup brings its own firewall, and somebody may have changed it from the browser.
    private struct Moment: Hashable {
        let endedJobs: Int?
        let isInFront: Bool
    }

    var body: some View {
        Group {
            switch desk.state.reading {
            case .pending: Color.clear.frame(height: 1)
            case .failed(let reason): FailedReading(title: "Pare-feu", reason: reason) { await desk.state.load() }
            case .ready: board
            }
        }
        .task(id: Moment(endedJobs: session.endedJobs[machine.id], isInFront: isInFront)) {
            async let (names, supplies): (Void, Void) = (server.state.load(), supplies.load())
            await desk.state.load()
            _ = await (names, supplies)
        }
        .sheet(item: $writing) { writing in
            RuleEditor(writing.draft, context: context) { rule in
                desk.ask(writing.companions.map(FirewallChange.addRule) + [writing.draft.place == nil ? .addRule(rule) : .replaceRule(rule)])
            }
        }
        .sheet(item: Bindable(desk).closing) { closing in
            ClosingSheet(
                closing: closing, title: "Plus rien n’entrera dans \(machine.name)",
                consequence: "Aucune règle n’accepte de connexion\u{00A0}: \(door.spoken) et les sites web seront coupés.",
                confirmation: "Tout fermer", rescue: "Laisser entrer \(door.spoken)"
            )
        }
    }

    private var board: some View {
        let hurdle = Hurdle(desk.firewall, now: file.setup.value?.current.networkCards(in: machine.kind), next: cards)
        return VStack(alignment: .leading, spacing: Spacing.block) {
            DeskRefusal(desk: desk) { writing = Writing(draft: $0) }
            ProtectionTiles(desk: desk, machine: machine, file: file)
            if hurdle == .nothingSet {
                FirstRules(desk: desk, machine: machine, door: door) { writing = Writing(draft: RuleDraft(), companions: $0) }
                    .id(door.name)
            } else {
                notice(of: hurdle)
                RulesBlock(
                    desk: desk, context: context, nothing: desk.firewall.isClosed ? ("lock", "Rien n’entre dans \(machine.name)") : ("list.bullet", "Aucune règle"),
                    starters: Service.usual, isMain: hurdle == nil
                ) { writing = Writing(draft: $0) }
            }
            SavedAddressesBlock(desk: desk, use: use)
            if hurdle == nil {
                JournalBlock(desk: desk, link: session.link.parts.firewall, rules: desk.firewall.rules, context: context, names: session.namesByAddress) { writing = Writing(draft: $0) }
            }
            FirewallOptionsBlock(desk: desk)
        }
        .animation(Motion.layout, value: hurdle)
    }

    @ViewBuilder private func notice(of hurdle: Hurdle?) -> some View {
        switch hurdle {
        case .isOff:
            HurdleNotice(symbol: "shield.slash", text: "Le pare-feu est éteint\u{00A0}: ces règles n’ont pas encore d’effet") {
                Button("Activer le pare-feu") { desk.ask(desk.setting(.firewallIsOn, to: true)) }
            }
        case .noCardBehind(let card):
            HurdleNotice(symbol: "exclamationmark.shield", text: "Aucune carte réseau ne passe par le pare-feu\u{00A0}: il ne filtre rien") {
                Button("Y faire passer \(card)") { desk.put(card, behind: true, in: file) }
            }
        case .noCard:
            HurdleNotice(symbol: "exclamationmark.shield", text: "Cette machine n’a pas de carte réseau\u{00A0}: il n’y a rien à filtrer") { EmptyView() }
        case .datacenterIsOff:
            HurdleNotice(symbol: "exclamationmark.shield", text: "Le pare-feu du serveur est éteint\u{00A0}: rien n’est filtré") {
                Button("Voir celui du serveur") { navigator.open(.host(.firewall)) }
            }
        case .nothingSet, nil:
            EmptyView()
        }
    }

    /// Proxmox lets a name go even when rules use it. They then stop meaning anything.
    private func use(of name: String) -> String? {
        let count = desk.firewall.rules(using: name).count
        return switch count {
        case 0: nil
        case 1: "Une règle s’en sert, et n’aura plus d’effet."
        default: "\(count) règles s’en servent, et n’auront plus d’effet."
        }
    }

    private var cards: [NetworkCard] { file.configuration.networkCards(in: machine.kind) }

    private var context: RuleContext {
        RuleContext(
            services: supplies.services, groups: supplies.groups.value ?? [], book: AddressBook(own: desk.firewall, shared: server.firewall),
            cards: cards.map { Choice($0.id, "\($0.id), \($0.bridge ?? "débranchée")") }, localNetwork: localNetwork
        )
    }

    private var door: Service { Self.door(of: file) }
    private static func door(of file: MachineFile) -> Service { .door(to: file.configuration[.system]) }

    /// The one the machine is plugged into, as far as the server has an address there.
    private var localNetwork: String? {
        let bridges = Set(cards.compactMap(\.bridge))
        let address = session.offers[machine.node]?.bridges.first { bridges.contains($0.name) && $0.address != nil }?.address
        return address.flatMap { try? AddressRange($0).text }
    }
}
