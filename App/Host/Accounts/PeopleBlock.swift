import ProxmoxKit
import SwiftUI

/// Everybody who can enter, each with the programs that do it in his name.
struct PeopleBlock: View {
    let desk: AccountsDesk
    let accounts: Accounts
    let machines: [Machine]

    var body: some View {
        Block(title: "Qui peut entrer", detail: String(accounts.users.count)) {
            VStack(spacing: 2) {
                ForEach(accounts.users) { account in
                    row(for: account)
                    ForEach(account.tokens) { row(for: $0, of: account) }
                }
            }
        }
    }

    private func row(for account: Account) -> some View {
        let summary = accounts.summary(of: account.holder, among: machines, in: desk.pools.value ?? [])
        let obstacle = account.enters ? desk.obstacle(to: [.update(account.turned(on: false))]) : nil
        return AccessRow(holder: account.holder, about: account.about, title: summary.title, detail: summary.detail, role: nil, share: summary.share, origin: account.state ?? obstacle) {
            EnterSwitch(isOn: account.enters, obstacle: obstacle) { desk.send([.update(account.turned(on: $0))]) }
            IconMenu(title: "Autres actions") {
                CommandItem(title: "Modifier…", symbol: "slider.horizontal.3") { desk.sheet = .account(AccountDraft(account)) }
                CommandItem(title: "Donner un accès…", symbol: "person.badge.key", obstacle: account.id == .root ? "Il peut déjà tout" : nil) { desk.sheet = .grant(GrantDraft(for: account.holder)) }
                CommandItem(title: "Nouveau jeton…", symbol: "key") { desk.sheet = .token(TokenDraft(for: account.id)) }
                CommandItem(title: "Mot de passe…", symbol: "ellipsis.rectangle", obstacle: keepsPassword(of: account) ? nil : "Il est gardé par \(account.id.realm)") { desk.sheet = .password(account.id) }
                CommandItem(title: "Supprimer…", symbol: "trash", obstacle: desk.obstacle(to: [.remove(account.id)])) { desk.sheet = .loss(loss(of: account)) }
            }
        }
    }

    private func row(for token: AccountToken, of account: Account) -> some View {
        let holder = token.holder(of: account.id)
        let summary = accounts.summary(of: holder, among: machines, in: desk.pools.value ?? [])
        let isOwn = holder == desk.own
        let isOn = account.enters && !token.end.isOver
        // Deleted, renewed or turned off: whoever enters with it is out.
        let obstacle = desk.obstacle(to: [.removeToken(token.id, of: account.id)])
        return AccessRow(
            holder: holder, name: isOwn ? "Trame" : nil, about: isOwn ? "Cette app, sur ce Mac" : token.comment.isEmpty ? "Jeton d’API" : token.comment, title: summary.title,
            detail: token.isUnrestricted ? "Tout ce que peut \(account.id)" : summary.detail ?? accounts.limit(of: holder, in: desk.pools.value ?? []), role: nil, share: summary.share, origin: token.end?.endWords ?? obstacle, isBelow: true
        ) {
            EnterSwitch(isOn: isOn, obstacle: !account.enters ? "\(account.id) n’entre pas" : isOn ? obstacle : nil) { desk.turn(token, of: account.id, on: $0) }
            IconMenu(title: "Autres actions") {
                CommandItem(title: "Modifier…", symbol: "slider.horizontal.3") { desk.sheet = .token(TokenDraft(token, of: account.id)) }
                CommandItem(title: "Donner un accès…", symbol: "person.badge.key", obstacle: token.isUnrestricted ? "Il a déjà tout ce que peut \(account.id)" : nil) { desk.sheet = .grant(GrantDraft(for: holder)) }
                CommandItem(title: "Nouveau secret…", symbol: "arrow.trianglehead.2.clockwise.rotate.90", obstacle: obstacle) { desk.sheet = .loss(renewal(of: token, account)) }
                CommandItem(title: "Supprimer…", symbol: "trash", obstacle: obstacle) { desk.sheet = .loss(loss(of: token, account)) }
            }
        }
    }

    private func keepsPassword(of account: Account) -> Bool { desk.realms.value?.first { $0.id == account.id.realm }?.kind.keepsPasswords ?? true }

    private func loss(of account: Account) -> AccountsSheet.Loss {
        let programs = account.tokens.map(\.name).formatted(.list(type: .and).locale(.french))
        return .init(
            title: "Supprimer \(account.id)", consequence: "Il n’entrera plus, et ses accès sont perdus." + (account.tokens.isEmpty ? "" : " Ses jetons non plus\u{00A0}: \(programs)."), name: "\(account.id)", confirmation: "Supprimer"
        ) { [desk] in desk.send([.remove(account.id)]) }
    }

    private func loss(of token: AccountToken, _ account: Account) -> AccountsSheet.Loss {
        .init(title: "Supprimer le jeton \(token.name)", consequence: "Le programme qui s’en sert n’entrera plus. Son secret est perdu pour de bon.", name: token.name, confirmation: "Supprimer") { [desk] in
            desk.send([.removeToken(token.id, of: account.id)])
        }
    }

    private func renewal(of token: AccountToken, _ account: Account) -> AccountsSheet.Loss {
        .init(title: "Nouveau secret pour \(token.name)", consequence: "Le programme qui s’en sert n’entrera plus avant d’avoir reçu le nouveau.", name: token.name, confirmation: "Remplacer") { [desk] in
            desk.renew(token, of: account.id)
        }
    }
}

/// Whether somebody may enter, changed in one press unless it would shut everybody out.
private struct EnterSwitch: View {
    let isOn: Bool
    /// Why it cannot be turned off.
    let obstacle: String?
    let turn: (Bool) -> Void

    var body: some View {
        Switch(title: "Peut entrer", isOn: Binding { isOn } set: { turn($0) })
            .held(by: obstacle, title: isOn ? "Peut entrer" : "Ne peut pas entrer")
            .padding(.trailing, 4)
    }
}
