import ProxmoxKit
import SwiftUI

/// What is typed about somebody, new or not.
nonisolated struct AccountDraft: Hashable {
    /// `nil` for somebody new.
    let origin: Account?
    var account: Account
    /// Of somebody new, where Proxmox keeps it. Empty: only its tokens enter.
    var password = ""
    var access = FirstAccess()

    init(_ account: Account? = nil) { (origin, self.account) = (account, account ?? Account(UserID(name: "", realm: "pve"))) }

    func check(among accounts: Accounts) -> TypingCheck {
        let (id, name) = (account.id, account.id.name)
        if origin != nil { return .valid }
        if name.isEmpty { return .empty }
        if accounts[id] != nil { return .wrong("Ce compte existe déjà") }
        if name.contains(where: { $0.isWhitespace || ":/".contains($0) }) { return .wrong("Sans espace, ni «\u{00A0}:\u{00A0}», ni «\u{00A0}/\u{00A0}»") }
        return "\(id)".count > 64 ? .wrong("64 caractères au plus") : .valid
    }

    var passwordCheck: TypingCheck { .password(hasPassword ? password : "") }

    var mailCheck: TypingCheck { account.mail.isEmpty ? .empty : account.mail.wholeMatch(of: /[^\s@]+@[^\s@]+/) == nil ? .unfinished("Une adresse complète") : .valid }

    var hasPassword: Bool { account.id.realm == "pve" }

    func isReady(among accounts: Accounts) -> Bool {
        check(among: accounts) == .valid && passwordCheck.isAcceptable && mailCheck.isAcceptable && (origin == nil ? access.isChosen : account != origin)
    }

    var changes: [AccountsChange] {
        origin == nil ? [.add(account, hasPassword ? NewPassword(password) : nil)] + access.grants(to: account.holder).map(AccountsChange.give) : [.update(account)]
    }
}

struct AccountSheet: View {
    let desk: AccountsDesk
    let accounts: Accounts
    let machines: [Machine]
    @State var draft: AccountDraft

    var body: some View {
        let obstacle = desk.obstacle(to: draft.changes)
        SheetFrame(
            title: draft.origin.map { "Modifier \($0.id)" } ?? "Nouveau compte", symbol: "person.crop.circle", confirmation: draft.origin == nil ? "Créer le compte" : "Enregistrer",
            isReady: draft.isReady(among: accounts) && obstacle == nil, width: 600
        ) {
            desk.send(draft.changes, from: .account(draft))
        } content: {
            if draft.origin == nil {
                FieldGrid {
                    Field(title: "Nom") { CheckedEntry(title: "Nom", text: Binding { draft.account.id.name } set: { rename($0, in: draft.account.id.realm) }, prompt: "camille", check: draft.check(among: accounts)) }
                    Field(title: "Gardé par") {
                        PickerField(title: "Gardé par", selection: Binding { draft.account.id.realm } set: { rename(draft.account.id.name, in: $0) }, choices: realms)
                        if draft.account.id.realm == "pam" { Text("Il doit déjà exister sous Linux, sur le serveur").font(.small).foregroundStyle(Theme.secondary) }
                    }
                }
                if draft.hasPassword { PasswordField(password: $draft.password, check: draft.passwordCheck, prompt: "Aucun, seulement des jetons") }
                FirstAccessField(access: $draft.access, machines: machines)
                AdvancedFold { details }
            } else {
                details
            }
            if let obstacle { Explanation(text: obstacle) }
        }
    }

    @ViewBuilder private var details: some View {
        FieldGrid {
            Field(title: "Prénom") { TextEntry(title: "Prénom", text: $draft.account.firstName) }
            Field(title: "Nom de famille") { TextEntry(title: "Nom de famille", text: $draft.account.lastName) }
            Field(title: "Mail") { CheckedEntry(title: "Mail", text: $draft.account.mail, prompt: "camille@example.com", check: draft.mailCheck) }
            EndField(end: $draft.account.end)
        }
        Field(title: "Note") { TextEntry(title: "Note", text: $draft.account.comment) }
        if !accounts.groups.isEmpty {
            Field(title: "Groupes") { ToggleSet(choices: accounts.groups.map { Choice($0.name, $0.name) }, selection: Binding { Array(draft.account.groups) } set: { draft.account.groups = Set($0) }) }
        }
    }

    private var realms: [Choice<String>] {
        let realms = desk.realms.value ?? [RealmDefinition("pve", .pve), RealmDefinition("pam", .pam)]
        // Proxmox first: that is where somebody can be added without anything else to do.
        return realms.sorted { $0.kind == .pve && $1.kind != .pve }.map { Choice($0.id, $0.kind.isBuiltIn ? $0.kind.title : "\($0.id) (\($0.kind.title))") }
    }

    private func rename(_ name: String, in realm: String) { draft.account.id = UserID(name: name, realm: realm) }
}
