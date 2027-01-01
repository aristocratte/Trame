import ProxmoxKit
import SwiftUI

/// Where a new machine is told what it still needs.
nonisolated enum DraftPlace: Hashable, Sendable {
    case system, name, number, password, address, disk
}

extension NewMachine.Lack {
    /// In plain words.
    var words: String {
        switch self {
        case .system: "Il manque un système"
        case .name: "Il manque un nom"
        case .number(let flaw): "Numéro\u{00A0}: \(flaw.prefix(1).lowercased())\(flaw.dropFirst())"
        case .disk: "Il manque un disque"
        case .longerPassword: "Mot de passe\u{00A0}: \(RootAccess.shortestPassword) caractères au moins"
        case .access: "Il manque un mot de passe ou une clé"
        }
    }

    var place: DraftPlace {
        switch self {
        case .system: .system
        case .name: .name
        case .number: .number
        case .disk: .disk
        case .longerPassword, .access: .password
        }
    }
}

extension View {
    /// Where the page leads when this is what is lacking. A ring shows it for a moment, unless it holds a field, whose own ring says enough.
    func place(_ place: DraftPlace, sought: DraftPlace?) -> some View {
        overlay {
            RoundedRectangle(cornerRadius: Radius.block)
                .strokeBorder(Theme.accent, lineWidth: 1.5)
                .opacity(sought == place ? 1 : 0)
        }
        .id(place)
    }
}
