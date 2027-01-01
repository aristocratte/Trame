import ProxmoxKit
import SwiftUI

/// Whether the machine is protected, what gets in and what gets out.
struct ProtectionTiles: View {
    let desk: FirewallDesk
    let machine: Machine
    let file: MachineFile

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.block) {
            ShieldTile(desk: desk, machine: machine, file: file)
                .frame(width: 220)
            passage(.incoming, policy: .incomingPolicy, ends: ("globe", machine.symbol))
            passage(.outgoing, policy: .outgoingPolicy, ends: (machine.symbol, "globe"))
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func passage(_ direction: FirewallRule.Direction, policy: Setting<String>, ends: (String, String)) -> some View {
        PassageTile(direction: direction, isOn: desk.firewall.options[.firewallIsOn], passage: Passage(direction, of: desk.firewall), ends: ends, policy: desk.binding(policy))
    }
}

private struct ShieldTile: View {
    let desk: FirewallDesk
    let machine: Machine
    let file: MachineFile

    var body: some View {
        let protection = Protection(desk.firewall, on: file.setup.value?.current.networkCards(in: machine.kind) ?? [])
        SettingTile(entry: FirewallOption.isOn, title: "Pare-feu", symbol: protection.symbol, tint: protection.color) {
            Switch(title: "Pare-feu", isOn: desk.binding(.firewallIsOn))
        } content: {
            Text(protection.title)
                .font(.figure)
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.opacity)
                .help(desk.firewall.datacenterIsOn == nil ? "Proxmox ne filtre que si son pare-feu général est allumé lui aussi." : "")
            Spacer(minLength: 0)
            CardsBehindFirewall(desk: desk, machine: machine, file: file)
        }
        .animation(Motion.state, value: protection)
    }
}

extension FirewallDesk {
    /// Puts a card behind the firewall, or takes it out. That belongs to the machine: nothing is sent before it is applied.
    func put(_ card: NetworkCard.ID, behind isBehind: Bool, in file: MachineFile) {
        warn(if: isBehind && firewall.isClosed) { withAnimation(Motion.state) { file[.hasFirewall(card)] = isBehind } }
    }
}

/// The cards that go through the firewall. That is written in the machine, so it waits to be applied like the rest of it.
private struct CardsBehindFirewall: View {
    let desk: FirewallDesk
    let machine: Machine
    let file: MachineFile

    var body: some View {
        let cards = file.configuration.networkCards(in: machine.kind)
        if !cards.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text("Cartes filtrées")
                        .font(.small)
                        .foregroundStyle(Theme.secondary)
                    ForEach(cards) { ChangeMark(option: $0.id) }
                }
                ToggleSet(choices: cards.map { Choice($0.id, $0.id) }, selection: Binding {
                    cards.filter(\.hasFirewall).map(\.id)
                } set: { selected in
                    for card in cards where card.hasFirewall != selected.contains(card.id) { desk.put(card.id, behind: !card.hasFirewall, in: file) }
                })
            }
        }
    }
}

extension Protection {
    fileprivate var title: String {
        switch self {
        case .off: "Non protégée"
        case .powerless: "Sans effet"
        case .partial: "En partie protégée"
        case .open: "Ouverte à tout"
        case .full: "Protégée"
        }
    }

    fileprivate var symbol: String {
        switch self {
        case .off: "shield.slash"
        case .powerless, .partial, .open: "exclamationmark.shield"
        case .full: "checkmark.shield"
        }
    }

    fileprivate var color: Color? {
        switch self {
        case .off: nil
        case .powerless, .partial, .open: Theme.warning
        case .full: Theme.good
        }
    }
}
