import ProxmoxKit
import SwiftUI

/// Before anything is set: what may come in is chosen first, then one press writes the rules that say so and turns the firewall on.
struct FirstRules: View {
    let desk: FirewallDesk
    let machine: Machine
    /// Opens the editor for something else, and is given the rules already chosen.
    let write: ([FirewallRule]) -> Void
    private let services: [Service]
    @State private var chosen: Set<String>

    /// - Parameter door: how people get into this machine, chosen from the start so that nobody is shut out.
    init(desk: FirewallDesk, machine: Machine, door: Service, write: @escaping ([FirewallRule]) -> Void) {
        (self.desk, self.machine, self.write) = (desk, machine, write)
        services = [door] + Service.usual.filter { $0 != door && $0.name != "SSH" }
        _chosen = State(initialValue: [door.name])
    }

    var body: some View {
        Block(title: "Que laisser entrer dans \(machine.name)\u{00A0}?") {
            EvenRows(minimum: 146, maximum: 400, spacing: 8) {
                ForEach(services) { service in
                    ServiceTile(symbol: service.symbol, title: service.name, detail: service.ports, isSelected: chosen.contains(service.name), hasMark: true) {
                        if chosen.remove(service.name) == nil { chosen.insert(service.name) }
                    }
                }
                ServiceTile(symbol: "plus", title: "Autre chose", detail: "Service ou port", isSelected: false) { write(rules) }
            }
            HStack(spacing: 16) {
                Text(outcome)
                    .font(.text)
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(1)
                    .contentTransition(.opacity)
                    .animation(Motion.state, value: outcome)
                Spacer(minLength: 0)
                Button("Activer le pare-feu", action: start).buttonStyle(.primary)
            }
            .padding(.top, 4)
        }
    }

    private var accepted: [Service] { services.filter { chosen.contains($0.name) } }

    /// « SSH et HTTPS entreront, le reste sera ignoré »
    private var outcome: String {
        let rest = Verdict(rawValue: desk.firewall.options[.incomingPolicy]) ?? .ignore
        if rest == .accept { return "Tout entrera" }
        if accepted.isEmpty { return "Rien n’entrera" }
        let names = accepted.map(\.spoken).formatted(.list(type: .and).locale(.french))
        return "\(names.prefix(1).uppercased())\(names.dropFirst()) \(accepted.count == 1 ? "entrera" : "entreront"), le reste sera \(rest.outcome.lowercased())"
    }

    /// The last one first, since Proxmox puts each new rule above the others.
    private var rules: [FirewallRule] { accepted.reversed().map { FirewallRule(macro: $0.name) } }

    /// The firewall comes last: until then, nothing is cut.
    private func start() { desk.ask(rules.map(FirewallChange.addRule) + [desk.setting(.firewallIsOn, to: true)]) }
}
