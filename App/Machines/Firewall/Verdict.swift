import ProxmoxKit
import SwiftUI

/// What becomes of what a rule is about, or of what no rule is about.
nonisolated enum Verdict: String, CaseIterable, Hashable, Sendable {
    case accept = "ACCEPT"
    /// Thrown away without a word: whoever sent it waits for nothing.
    case ignore = "DROP"
    /// Thrown away, and whoever sent it is told.
    case refuse = "REJECT"

    /// « Accepter SSH »
    var verb: String {
        switch self {
        case .accept: "Accepter"
        case .ignore: "Ignorer"
        case .refuse: "Refuser"
        }
    }

    /// « Le reste est ignoré »
    var outcome: String {
        switch self {
        case .accept: "Accepté"
        case .ignore: "Ignoré"
        case .refuse: "Refusé"
        }
    }

    var color: Color { self == .accept ? Theme.good : Theme.danger }

    static let help = "Ignorer (DROP) jette sans répondre, refuser (REJECT) prévient l’expéditeur."
}

nonisolated extension FirewallRule {
    /// `nil` for a security group, whose own rules decide.
    var verdict: Verdict? { direction == .group ? nil : Verdict(rawValue: action) }

    /// Nothing after it, in the same direction, is ever tried.
    var isAboutEverything: Bool {
        [macro, transport, source, sourcePort, destination, destinationPort, card].allSatisfy { $0 == nil }
    }
}

nonisolated extension FirewallRule.Direction {
    var title: String {
        switch self {
        case .incoming: "Entrant"
        case .outgoing: "Sortant"
        case .forwarded: "Traversant"
        case .group: "Groupe"
        }
    }

    var symbol: String {
        switch self {
        case .incoming: "arrow.down.left"
        case .outgoing: "arrow.up.right"
        case .forwarded: "arrow.left.arrow.right"
        case .group: "square.stack.3d.up"
        }
    }
}
