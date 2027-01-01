import ProxmoxKit
import SwiftUI

nonisolated extension AccessHolder {
    /// `camille@pve`, `famille`, `sauvegarde`
    var title: String {
        switch self {
        case .user(let name), .group(let name): name
        case .token(let name): name.split(separator: "!").last.map(String.init) ?? name
        }
    }

    /// What kind of holder it is, for somebody who does not know how Proxmox names them.
    var detail: String {
        switch self {
        case .user(let name): switch name.split(separator: "@").last {
            case "pam": "Compte Linux du serveur"
            case "pve": "Compte Proxmox"
            case let realm?: "Compte de \(realm)"
            case nil: "Compte"
            }
        case .group: "Groupe"
        case .token: "Jeton d’API de \(account ?? "")"
        }
    }

    /// Two letters of the name. `nil` for what is not a person.
    var initials: String? {
        guard case .user(let name) = self else { return nil }
        let account = name[..<(name.lastIndex(of: "@") ?? name.endIndex)]
        let words = account.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
        return (words.count > 1 ? words.prefix(2).map { String($0.prefix(1)) }.joined() : String(account.prefix(2))).uppercased()
    }

    /// The account that can always do everything, whatever is written.
    static let administrator = AccessHolder.user("root@pam")
}

/// Who somebody is, in a square: initials for a person, a symbol for the rest.
struct HolderTile: View {
    let holder: AccessHolder

    var body: some View {
        if let initials = holder.initials {
            Text(initials)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Theme.secondary)
                .frame(width: 32, height: 32)
                .background(Theme.control, in: .circle)
                .accessibilityHidden(true)
        } else if case .group = holder {
            IconTile(symbol: "person.2")
        } else {
            IconTile(symbol: "key")
        }
    }
}

nonisolated extension AccessGrant {
    var place: AccessPlace { AccessPlace(path) }
}
