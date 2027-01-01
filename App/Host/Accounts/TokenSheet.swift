import ProxmoxKit
import SwiftUI

/// What is typed about a token, new or not.
nonisolated struct TokenDraft: Hashable {
    let user: UserID
    /// `nil` for a new one.
    let origin: AccountToken?
    var token: AccountToken
    /// When it only has what it is given.
    var access = FirstAccess()

    init(for user: UserID) { (self.user, origin, token) = (user, nil, AccountToken("", isUnrestricted: false)) }
    init(_ token: AccountToken, of user: UserID) { (self.user, origin, self.token) = (user, token, token) }

    func check(among accounts: Accounts) -> TypingCheck {
        if origin != nil { return .valid }
        if token.name.isEmpty { return .empty }
        if accounts[user]?.tokens.contains(where: { $0.name == token.name }) == true { return .wrong("Ce jeton existe déjà") }
        if token.name.wholeMatch(of: /[A-Za-z][A-Za-z0-9._\-]*/) == nil { return .wrong("Une lettre sans accent, puis des lettres, des chiffres et des tirets") }
        return token.name.count < 2 ? .unfinished("Deux caractères au moins") : "\(user)!\(token.name)".count > 64 ? .wrong("Trop long") : .valid
    }

    /// Whether what it may do has to be chosen here: it would have nothing otherwise.
    func needsAccess(in accounts: Accounts) -> Bool {
        !token.isUnrestricted && (origin == nil || origin?.isUnrestricted == true && !accounts.grants.contains { $0.holder == token.holder(of: user) })
    }

    var firstGrants: [AccessGrant] { token.isUnrestricted ? [] : access.grants(to: token.holder(of: user)) }

    /// The accounts with it, and with what it is given.
    func outcome(in accounts: Accounts) -> Accounts {
        guard var account = accounts[user] else { return accounts }
        account.tokens = account.tokens.filter { $0.id != token.id } + [token]
        return firstGrants.reduce(accounts.applying(.update(account))) { $0.applying(.give($1)) }
    }

    /// Of one that exists: a new one is made by the desk, for its secret. Its rights come first, so that there is no moment without any.
    var changes: [AccountsChange] { origin == nil || token == origin && firstGrants.isEmpty ? [] : firstGrants.map(AccountsChange.give) + [.updateToken(token, of: user)] }
}

struct TokenSheet: View {
    let desk: AccountsDesk
    let accounts: Accounts
    let machines: [Machine]
    @State var draft: TokenDraft

    var body: some View {
        let needsAccess = draft.needsAccess(in: accounts)
        let obstacle = desk.obstacle(to: draft.changes)
        SheetFrame(
            title: draft.origin.map { "Modifier \($0.holder(of: draft.user) == desk.own ? "Trame" : $0.name)" } ?? "Nouveau jeton pour \(draft.user)", symbol: "key", confirmation: draft.origin == nil ? "Créer le jeton" : "Enregistrer",
            isReady: draft.check(among: accounts) == .valid && (!needsAccess || draft.access.isChosen) && (draft.origin == nil || !draft.changes.isEmpty) && obstacle == nil, width: 600
        ) {
            if draft.origin == nil { desk.create(draft) } else { desk.send(draft.changes, from: .token(draft)) }
        } content: {
            if draft.origin == nil { Field(title: "Nom") { CheckedEntry(title: "Nom", text: $draft.token.name, prompt: "sauvegarde", check: draft.check(among: accounts)) } }
            Field(title: "Droits") {
                Segments(choices: [Choice(false, "Ce qu’on lui donne"), Choice(true, "Tout ce que peut \(draft.user)")], selection: $draft.token.isUnrestricted)
            }
            if needsAccess {
                FirstAccessField(access: $draft.access, machines: machines)
                if let limit = draft.outcome(in: accounts).limit(of: draft.token.holder(of: draft.user), in: desk.pools.value ?? []) { Remark(text: limit) }
            }
            FieldGrid {
                EndField(end: $draft.token.end)
                Field(title: "Note") { TextEntry(title: "Note", text: $draft.token.comment, prompt: "Le programme qui s’en sert") }
            }
            if let obstacle { Explanation(text: obstacle) }
        }
    }
}
