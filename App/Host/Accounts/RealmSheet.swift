import ProxmoxKit
import SwiftUI

/// What is typed about a realm, new or not.
nonisolated struct RealmDraft: Hashable {
    /// `nil` for a new one.
    let origin: RealmDefinition?
    var realm: RealmDefinition
    /// The password of the reader, or the secret of the client. Never read again.
    var secret = ""
    /// Proxmox enters the directory before it writes anything.
    var isTried = true

    init(_ realm: RealmDefinition) { (origin, self.realm) = (realm, realm) }

    init(new kind: RealmDefinition.Kind) {
        (origin, realm) = (nil, RealmDefinition("", kind))
        switch kind {
        case .ldap: (realm.nameAttribute, realm.encryption) = ("uid", .tls)
        case .ad: realm.encryption = .tls
        // Whoever comes for the first time could not enter otherwise.
        case .openid: (realm.nameClaim, realm.createsAccounts) = ("username", true)
        case .pam, .pve, .other: break
        }
    }

    func check(among realms: [RealmDefinition]) -> TypingCheck {
        if origin != nil { return .valid }
        if realm.id.count == 1 { return .unfinished("Deux caractères au moins") }
        if realm.id.first?.isLetter == false { return .wrong("Une lettre d’abord") }
        return realm.id.count > 32 ? .wrong("32 caractères au plus") : .name(realm.id, taken: realms.map(\.id))
    }

    var serverCheck: TypingCheck { .server(realm.server) }

    var issuerCheck: TypingCheck {
        if realm.issuer.isEmpty { return .empty }
        return URL(string: realm.issuer).map { ["https", "http"].contains($0.scheme) && $0.host()?.isEmpty == false } == true ? .valid : .unfinished("Une adresse complète, comme https://id.example.com")
    }

    func isReady(among realms: [RealmDefinition]) -> Bool {
        let isFilled = switch realm.kind {
        case .ldap: serverCheck == .valid && !realm.base.isEmpty && !realm.nameAttribute.isEmpty
        case .ad: serverCheck == .valid && !realm.domain.isEmpty
        case .openid: issuerCheck == .valid && !realm.clientID.isEmpty
        case .pam, .pve, .other: false
        }
        return isFilled && TypingCheck.server(realm.fallbackServer).isAcceptable && check(among: realms) == .valid && (realm != origin || !secret.isEmpty)
    }
}

struct RealmSheet: View {
    let desk: AccountsDesk
    @State var draft: RealmDraft

    var body: some View {
        let realms = desk.realms.value ?? []
        let kind = draft.realm.kind
        SheetFrame(
            title: draft.origin.map { "Modifier \($0.id)" } ?? "Nouveau domaine \(kind.title)", symbol: kind.symbol, confirmation: draft.origin == nil ? "Ajouter" : "Enregistrer", isReady: draft.isReady(among: realms), width: 600
        ) {
            desk.ask(from: .realm(draft)) { [draft] link throws(ProxmoxError) in
                if let origin = draft.origin { try await link.change(origin, to: draft.realm, secret: draft.secret, isTried: draft.isTried) } else { try await link.add(draft.realm, secret: draft.secret, isTried: draft.isTried) }
            }
        } content: {
            FieldGrid {
                if draft.origin == nil { Field(title: "Nom") { CheckedEntry(title: "Nom", text: $draft.realm.id, prompt: "maison", check: draft.check(among: realms)) } }
                if kind == .openid { OpenIDFields(draft: $draft) } else { DirectoryFields(draft: $draft) }
            }
            AdvancedFold {
                if kind == .openid { OpenIDOptions(draft: $draft) } else { DirectoryOptions(draft: $draft) }
                Field(title: "Note") { TextEntry(title: "Note", text: $draft.realm.comment) }
                AnswerRow(title: "Proposé en premier", symbol: "text.line.first.and.arrowtriangle.forward") { Switch(title: "Proposé en premier", isOn: $draft.realm.isDefault) }
            }
        }
    }
}

private struct OpenIDFields: View {
    @Binding var draft: RealmDraft

    var body: some View {
        Field(title: "Adresse du fournisseur") { CheckedEntry(title: "Adresse du fournisseur", text: $draft.realm.issuer, prompt: "https://id.example.com", check: draft.issuerCheck) }
        Field(title: "Identifiant du client") { TextEntry(title: "Identifiant du client", text: $draft.realm.clientID, prompt: "proxmox") }
        Field(title: "Secret du client") { TextEntry(title: "Secret du client", text: $draft.secret, prompt: draft.origin == nil ? "Aucun" : "Inchangé", isSecret: true) }
    }
}

private struct OpenIDOptions: View {
    @Binding var draft: RealmDraft

    var body: some View {
        AnswerRow(title: "Créer le compte à la première venue, sans aucun droit", symbol: "person.badge.plus") { Switch(title: "Créer le compte", isOn: $draft.realm.createsAccounts) }
        FieldGrid {
            // Proxmox never lets it change afterwards.
            if draft.origin == nil {
                Field(title: "Nom du compte tiré de") {
                    PickerField(title: "Nom du compte tiré de", selection: $draft.realm.nameClaim, choices: [Choice("username", "username"), Choice("email", "email"), Choice("subject", "subject"), Choice("upn", "upn")])
                }
            }
            Field(title: "Ce qui est demandé (scopes)") { TextEntry(title: "Scopes", text: $draft.realm.scopes, prompt: "email profile") }
        }
    }
}

nonisolated extension TypingCheck {
    /// The name or the address of a server.
    fileprivate static func server(_ text: String) -> TypingCheck {
        text.isEmpty ? .empty : text.contains { !$0.isASCII || $0.isWhitespace || "/:@".contains($0) && !text.contains("::") } ? .wrong("Un nom ou une adresse, sans port ni «\u{00A0}ldap://\u{00A0}»") : .valid
    }
}
