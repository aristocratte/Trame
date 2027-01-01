import ProxmoxKit
import SwiftUI

/// All that somebody can do, in one line: the most he can, and where.
nonisolated struct AccessSummary: Equatable {
    /// « Utiliser »
    let title: String
    /// « Toutes les machines »
    var detail: String?
    /// How much it allows there, 0 to 1.
    let share: Double

    /// Never written anywhere, and always true of `root@pam`.
    static let administrator = AccessSummary(title: "Tout contrôler", detail: "Administrateur du serveur, toujours", share: 1)
}

nonisolated extension Accounts {
    func meaning(of grant: AccessGrant) -> RoleMeaning? {
        roles.first { $0.name == grant.role }.map { RoleMeaning($0, among: roles, at: grant.place) }
    }

    /// What he can really do, and not only what is written: a token never gets more than its account.
    func summary(of holder: AccessHolder, among machines: [Machine], in pools: [ResourcePool]) -> AccessSummary {
        if holder == .administrator { return .administrator }
        // What a token was given on the whole server may only count where its account has something. Of root, nothing is written anywhere.
        let paths = Set(["/"] + (grants(for: holder) + (holder.account.map { grants(for: .user($0)) } ?? [])).map(\.path))
        let given = paths.sorted().compactMap { path -> (place: AccessPlace, meaning: RoleMeaning)? in
            let privileges = privileges(of: holder, at: path, in: pools)
            let place = AccessPlace(path)
            return privileges.isEmpty ? nil : (place, RoleMeaning(AccessRole(name: "", privileges: Array(privileges)), among: roles, at: place))
        }
        guard let most = given.map(\.meaning).max(by: { $0.share < $1.share }) else { return AccessSummary(title: "Aucun accès", share: 0) }
        let alike = given.filter { $0.meaning.title == most.title }
        let others = given.count - alike.count
        let places = alike.map { $0.place.title(among: machines) }.joined(separator: ", ")
        return AccessSummary(title: most.title, detail: others == 0 ? places : "\(places)   et \(others) autre\(others > 1 ? "s" : "") accès", share: most.share)
    }

    /// What a token does not get of all that is given to it. `nil` when it gets everything, or when it is no token.
    func limit(of holder: AccessHolder, in pools: [ResourcePool]) -> String? {
        guard case .token = holder, let account = holder.account else { return nil }
        let isWhole = grants.filter { $0.holder == holder }.allSatisfy { grant in
            Set(roles.first { $0.name == grant.role }?.privileges ?? []).isSubset(of: privileges(of: .user(account), at: grant.path, in: pools))
        }
        if isWhole { return nil }
        return summary(of: holder, among: [], in: pools).share == 0 ? "Sans effet\u{00A0}: \(account) n’a pas cet accès lui-même" : "Limité par \(account), qui n’a pas tout cela"
    }
}

nonisolated extension Lockout {
    /// Under a command that cannot be used, and next to what cannot be sent.
    var words: String {
        switch self {
        case .ownToken, .ownAccount: "Trame s’en sert"
        case .ownRights: "Trame n’aurait plus aucun droit"
        case .lastAdministrator: "Plus personne ne pourrait administrer le serveur"
        case .root: "Proxmox ne va pas sans lui"
        }
    }
}

extension View {
    /// Off, and why, when somebody would be shut out by it.
    func held(by obstacle: String?, title: String) -> some View { disabled(obstacle != nil).help(obstacle ?? title) }
}

nonisolated extension Account {
    var fullName: String { [firstName, lastName].filter { !$0.isEmpty }.joined(separator: " ") }

    /// Who it is, for whoever does not know the account by its name. `nil` when nobody has said.
    var about: String? { [fullName, comment].first { !$0.isEmpty } }

    /// Why it does not enter, or until when it does.
    var state: String? { isOn ? end?.endWords : "Éteint" }

    /// Whether it enters now, as far as it is concerned.
    var enters: Bool { isOn && !end.isOver }

    func turned(on isOn: Bool) -> Account {
        var account = self
        account.isOn = isOn
        if isOn, end.isOver { account.end = nil }
        return account
    }
}

nonisolated extension Date? {
    /// Without an end, never.
    var isOver: Bool { map { $0 <= .now } ?? false }
}

nonisolated extension Date {
    /// « Jusqu’au 3 mars 2027 », « Fini depuis le 3 mars 2027 »
    var endWords: String { "\(self > .now ? "Jusqu’au" : "Fini depuis le") \(inFull)" }
}

nonisolated extension RealmDefinition.Kind {
    var title: String {
        switch self {
        case .pam: "Linux du serveur"
        case .pve: "Proxmox"
        case .ldap: "LDAP"
        case .ad: "Active Directory"
        case .openid: "OpenID Connect"
        case .other: "Autre"
        }
    }

    var symbol: String {
        switch self {
        case .pam: "terminal"
        case .pve: "server.rack"
        case .ldap, .ad: "book.closed"
        case .openid: "globe"
        case .other: "questionmark"
        }
    }
}

nonisolated extension SecondFactor.Kind {
    var title: String {
        switch self {
        case .codes: "Codes d’une application"
        case .passkey: "Clé d’accès"
        case .u2f: "Clé de sécurité"
        case .yubico: "YubiKey"
        case .recovery: "Codes de secours"
        }
    }

    var symbol: String {
        switch self {
        case .codes: "iphone"
        case .passkey: "person.badge.key"
        case .u2f, .yubico: "key"
        case .recovery: "list.number"
        }
    }
}
