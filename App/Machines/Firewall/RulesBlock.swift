import ProxmoxKit
import SwiftUI

/// The rules in the order they are tried: the first that matches decides.
struct RulesBlock: View {
    let desk: FirewallDesk
    let context: RuleContext
    var title = "Règles"
    /// Said when there is none.
    let nothing: (symbol: String, text: String)
    /// What is most often let in, a press away.
    let starters: [Service]
    /// Whether adding a rule is what is most worth doing on the page.
    var isMain = true
    /// A rule that belongs elsewhere than in this list.
    var elsewhere: (title: String, write: () -> Void)?
    /// Opens the editor on a new rule or on one that is there.
    let write: (RuleDraft) -> Void

    var body: some View {
        let rules = desk.firewall.rules
        Block(title: title, detail: rules.isEmpty ? nil : String(rules.count)) {
            if rules.isEmpty {
                EmptyLine(symbol: nothing.symbol, text: nothing.text) {
                    HStack(spacing: 8) {
                        ForEach(starters) { service in
                            Button { write(RuleDraft(.service(service.name))) } label: { Label(service.name, systemImage: "plus") }
                        }
                    }
                    .buttonStyle(.secondary)
                }
            } else {
                RuleList(desk: desk, context: context, write: write)
            }
        } actions: {
            if let groups = context.groups {
                IconMenu(title: "Autres façons d’ajouter") {
                    CommandItem(title: "Insérer un groupe de sécurité…", symbol: FirewallRule.Direction.group.symbol, obstacle: groups.isEmpty ? "Le serveur n’en a pas encore" : nil) { write(RuleDraft(.group)) }
                    if let elsewhere { CommandItem(title: elsewhere.title, symbol: "server.rack", perform: elsewhere.write) }
                }
            }
            Button { write(RuleDraft()) } label: { Label("Ajouter une règle", systemImage: "plus") }
                .buttonStyle(ActionButtonStyle(kind: isMain ? .primary : .secondary))
        }
    }
}

struct RuleList: View {
    let desk: FirewallDesk
    let context: RuleContext
    let write: (RuleDraft) -> Void
    @State private var held: RowDrag?

    private static let pitch = 54.0

    /// A rule that keeps being the same one when others move around it. Proxmox only knows places.
    private struct Line: Identifiable {
        struct ID: Hashable {
            let rule: FirewallRule
            /// Two rules can say the same thing.
            let copy: Int
        }

        let id: ID
        let rule: FirewallRule
    }

    private var lines: [Line] {
        var seen: [FirewallRule: Int] = [:]
        return desk.firewall.rules.map { rule in
            var words = rule
            (words.id, words.isOn) = (0, true)
            seen[words, default: 0] += 1
            return Line(id: .init(rule: words, copy: seen[words] ?? 0), rule: rule)
        }
    }

    var body: some View {
        let (lines, idle) = (lines, desk.firewall.idleRules)
        VStack(spacing: 2) {
            ForEach(lines) { line in
                let rule = line.rule
                let isHeld = held?.origin == rule.id
                RuleRow(
                    rule: rule, flaw: flaw(of: rule, among: idle), isHeld: isHeld, canMove: lines.count > 1,
                    isWatched: desk.shutsTheDoor([.removeRule(rule.id)]), remove: { desk.ask(.removeRule(rule.id)) },
                    isOn: Binding { rule.isOn } set: { isOn in
                        var changed = rule
                        changed.isOn = isOn
                        desk.ask(.replaceRule(changed))
                    }
                ) {
                    write(RuleDraft(rule))
                }
                .frame(height: Self.pitch - 2)
                .offset(y: held?.shift(of: rule.id) ?? 0)
                .zIndex(isHeld ? 1 : 0)
                .animation(isHeld ? nil : Motion.state, value: held?.destination)
                .gesture(drag(rule.id, among: lines.count), isEnabled: lines.count > 1)
                .accessibilityActions {
                    if rule.id > 0 { Button("Essayer plus tôt") { desk.ask(.moveRule(rule.id, to: rule.id - 1)) } }
                    if rule.id < lines.count - 1 { Button("Essayer plus tard") { desk.ask(.moveRule(rule.id, to: rule.id + 1)) } }
                }
                .transition(.opacity)
            }
        }
    }

    private func flaw(of rule: FirewallRule, among idle: Set<FirewallRule.ID>) -> RuleRow.Flaw? {
        guard rule.isOn else { return nil }
        if idle.contains(rule.id) { return .neverReached }
        if rule.direction == .group, let groups = context.groups, !groups.contains(where: { $0.name == rule.action }) { return .unknownGroup }
        return context.book.namesMissing(in: rule).first.map(RuleRow.Flaw.unknown)
    }

    private func drag(_ row: Int, among count: Int) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .global)
            .onChanged { held = RowDrag(origin: row, distance: $0.translation.height, pitch: Self.pitch, count: count) }
            .onEnded { _ in
                withAnimation(Motion.state) {
                    if let held, held.destination != held.origin { desk.ask(.moveRule(held.origin, to: held.destination)) }
                    held = nil
                }
            }
    }
}
