import ProxmoxKit
import SwiftUI

/// One rule, said in a sentence, with what can be done to it.
struct RuleRow: View {
    enum Flaw {
        /// One above it already decides for everything.
        case neverReached
        /// It uses the name of an address nobody knows.
        case unknown(String)
        case unknownGroup
    }

    let rule: FirewallRule
    /// Why it has no effect although it is on.
    let flaw: Flaw?
    /// Under the pointer, on its way to another place.
    let isHeld: Bool
    let canMove: Bool
    /// Whether taking it away is asked about by something that says more.
    let isWatched: Bool
    let remove: () -> Void
    @Binding var isOn: Bool
    let edit: () -> Void
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 12) {
            IconTile(symbol: rule.direction.symbol, tint: rule.isOn && flaw == nil ? rule.verdict?.color ?? Theme.accent : nil)
            VStack(alignment: .leading, spacing: 2) {
                RuleSentenceText(rule: rule)
                if !rule.facts.isEmpty {
                    Text(rule.facts.joined(separator: "   "))
                        .font(.small)
                        .monospacedDigit()
                        .foregroundStyle(Theme.secondary)
                }
            }
            .lineLimit(1)
            .help(RuleSentence(rule).text)
            Spacer(minLength: 12)
            if let flaw {
                Label(flaw.title, systemImage: "exclamationmark.triangle.fill")
                    .font(.small)
                    .foregroundStyle(Theme.warning)
                    .fixedSize()
                    .help(flaw.explanation)
            }
            HStack(spacing: 2) {
                IconButton(symbol: "pencil", title: "Modifier", isFilled: false, action: edit)
                if isWatched {
                    IconButton(symbol: "trash", title: "Supprimer", isFilled: false, action: remove)
                } else {
                    RemoveButton(title: "Supprimer", question: "Supprimer cette règle\u{00A0}?", perform: remove)
                }
                if canMove {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(isHeld ? Theme.ink : Theme.muted)
                        .frame(width: 30, height: 30)
                        .contentShape(.rect)
                        .pointerStyle(isHeld ? .grabActive : .grabIdle)
                        .help("Glisser pour changer l’ordre")
                }
            }
            Switch(title: RuleSentence(rule).text, isOn: $isOn)
        }
        .frame(maxHeight: .infinity)
        .padding(.horizontal, 10)
        .background(isHeld ? Theme.control : isHovered ? Theme.well : .clear, in: .rect(cornerRadius: Radius.tile))
        .contentShape(.rect)
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
        .padding(.horizontal, -10)
    }
}

extension RuleRow.Flaw {
    fileprivate var title: String {
        switch self {
        case .neverReached: "Jamais atteinte"
        case .unknown: "Adresse inconnue"
        case .unknownGroup: "Groupe inconnu"
        }
    }

    fileprivate var explanation: String {
        switch self {
        case .neverReached: "Une règle au-dessus décide déjà pour tout."
        case .unknown(let name): "\(name) n’est dans aucune adresse enregistrée\u{00A0}: la règle est sans effet."
        case .unknownGroup: "Ce groupe n’est plus sur le serveur\u{00A0}: la règle est sans effet."
        }
    }
}

/// A bin that asks once.
struct RemoveButton: View {
    let title: String
    var symbol = "trash"
    let question: String
    /// What goes with it, when that is not obvious.
    var consequence: String?
    let perform: () -> Void
    @State private var isAsking = false

    var body: some View {
        IconButton(symbol: symbol, title: title, isFilled: false) { isAsking = true }
            .popover(isPresented: $isAsking, arrowEdge: .bottom) {
                Confirmation(question: question, consequence: consequence, confirmation: title, perform: perform)
            }
    }
}
