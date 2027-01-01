import ProxmoxKit
import SwiftUI

/// Whether the server filters anything, what gets into the host and what gets out of it.
struct ServerProtectionTiles: View {
    let desk: ServerFirewallDesk
    /// Asked for before it goes up.
    let raise: () -> Void

    var body: some View {
        let wall = desk.wall()
        HStack(alignment: .top, spacing: Spacing.block) {
            shield(of: wall).frame(width: 220)
            PassageTile(direction: .incoming, isOn: wall.isUp, passage: wall.passage(.incoming), ends: ("globe", "server.rack"), policy: desk.whole.binding(.incomingPolicy))
            PassageTile(direction: .outgoing, isOn: wall.isUp, passage: wall.passage(.outgoing), ends: ("server.rack", "globe"), policy: desk.whole.binding(.outgoingPolicy))
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func shield(of wall: HostWall) -> some View {
        let isOn = desk.whole.firewall.options[.firewallIsOn]
        let filtered = isOn ? desk.guests.filter(\.isFiltered).map(\.machine.name) : []
        return SettingTile(entry: FirewallOption.isOn, title: "Pare-feu", symbol: isOn ? "checkmark.shield" : "shield.slash", tint: isOn ? Theme.good : nil) {
            Switch(title: "Pare-feu", isOn: Binding { isOn } set: { isOn in if isOn { raise() } else { desk.whole.ask(desk.whole.setting(.firewallIsOn, to: false)) } })
                .disabled(desk.work != nil)
        } content: {
            Text(desk.work != nil ? "En essai" : wall.isUp ? "Allumé" : isOn ? "Machines seulement" : "Éteint")
                .font(.figure)
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.opacity)
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 4) {
                Text("Machines filtrées").font(.small).foregroundStyle(Theme.secondary)
                Text(filtered.isEmpty ? "Aucune" : filtered.joined(separator: ", ")).font(.label).foregroundStyle(Theme.ink).lineLimit(2)
            }
        }
        .animation(Motion.state, value: isOn)
    }
}

nonisolated extension HostWall {
    /// The local network comes in first: nobody has to write that.
    fileprivate func passage(_ direction: FirewallRule.Direction) -> Passage {
        Passage(direction, of: Firewall(options: whole.options, rules: rules), byItself: direction == .incoming && trustedNetwork != nil ? ["réseau local"] : [])
    }
}
