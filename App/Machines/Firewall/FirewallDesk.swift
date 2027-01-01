import Observation
import ProxmoxKit
import SwiftUI

/// One firewall on show, and what is being asked of it.
@Observable
final class FirewallDesk {
    /// What keeps people from shutting a door behind them.
    struct Watch {
        /// Whether those who are watched over still get in.
        var openness: (Firewall) -> Guess = { Guess(!$0.isClosed) }
        /// The rule that would leave them a door in a firewall that shuts them out.
        var rescue: (Firewall) -> FirewallRule? = { _ in nil }
        /// Opens that door in another list, where it belongs more, and says whether it is open. `nil` when it has to be in this one.
        var doorElsewhere: (Firewall) -> (() async -> Bool)? = { _ in nil }
    }

    /// Something that would shut the door, until the person has said yes.
    struct Closing: Identifiable {
        let id = UUID()
        /// Does it, and leaves a door open. `nil` when that would come down to doing nothing.
        let letIn: (() -> Void)?
        let proceed: () -> Void
    }

    let place: FirewallPlace
    let state: ServerValue<Firewall, FirewallChange>
    var closing: Closing?
    @ObservationIgnored var watch: Watch

    init(place: FirewallPlace, link: any ServerFirewallLink, watch: Watch = Watch()) {
        (self.place, self.watch) = (place, watch)
        state = ServerValue(
            read: { () async throws(ProxmoxError) in try await link.firewall(of: place) },
            send: { (change, base, latest) async throws(ProxmoxError) in
                // Asked while another change was on its way. The digests are newer than what was on screen then, and would let it through.
                if change.countsOnPlaces, base.rules != latest.rules { throw Self.overtaken }
                do throws(ProxmoxError) {
                    try await link.change(change, of: place, digests: latest.digests)
                } catch .rejected(let message) where message.contains("detected modified configuration") {
                    throw Self.overtaken
                }
            },
            apply: { $0.applying($1) }
        )
    }

    /// Somebody else was faster: the change might reach the neighbour of the rule it is meant for.
    private nonisolated static let overtaken = ProxmoxError.rejected(
        "Quelqu’un d’autre vient de changer ce pare-feu. Votre modification n’a pas été faite, et voici les règles à jour."
    )

    /// As it will be once the server has answered.
    var firewall: Firewall { state.value ?? Firewall() }

    func ask(_ change: FirewallChange) { ask([change]) }

    /// Does it at once, unless it shuts the door: that is asked first.
    func ask(_ changes: [FirewallChange]) {
        guard shutsTheDoor(changes) else { return send(changes) }
        let letIn = watch.doorElsewhere(firewall.applying(changes)).map { open in { _ = Task { if await open() { self.send(changes) } } } }
        closing = Closing(letIn: letIn ?? leavingADoor(changes).map { changes in { self.send(changes) } }) { self.send(changes) }
    }

    /// The same with a door in front, in an order that never shuts it. `nil` when that would be no help, or would come down to doing nothing.
    private func leavingADoor(_ changes: [FirewallChange]) -> [FirewallChange]? {
        guard let door = watch.rescue(firewall.applying(changes)) else { return nil }
        var ways = [[.addRule(door)] + changes.map(\.underOneMore)]
        // A new rule goes above all the others, the door included: it waits, off, until the door is above it.
        if case .addRule(var rule)? = changes.first, changes.count == 1 {
            (rule.id, rule.isOn) = (1, true)
            var waiting = rule
            waiting.isOn = false
            ways.append([.addRule(waiting), .addRule(door), .replaceRule(rule)])
        }
        return ways.first { way in
            let next = firewall.applying(way)
            return watch.openness(next) >= watch.openness(firewall) && !next.saysTheSame(as: firewall)
        }
    }

    func shutsTheDoor(_ changes: [FirewallChange]) -> Bool { watch.openness(firewall.applying(changes)) < watch.openness(firewall) }

    private func send(_ changes: [FirewallChange]) { withAnimation(Motion.layout) { state.ask(changes) } }

    /// For what would shut the door without being a change of this firewall.
    func warn(if shuts: Bool, before proceed: @escaping () -> Void) {
        guard shuts else { return proceed() }
        let rescue = watch.rescue(firewall).map { rule in
            {
                // First, so that the door is never shut.
                self.send([.addRule(rule)])
                proceed()
            }
        }
        closing = Closing(letIn: rescue, proceed: proceed)
    }

    /// The change that gives an option another value.
    func setting<Value>(_ setting: Setting<Value>, to value: Value) -> FirewallChange {
        var options = firewall.options
        options[setting] = value
        return .options(ConfigurationChange(from: firewall.options, to: options))
    }

    /// Reads an option, and asks for it when it changes.
    func binding<Value>(_ setting: Setting<Value>) -> Binding<Value> {
        Binding { self.firewall.options[setting] } set: { self.ask(self.setting(setting, to: $0)) }
    }
}
