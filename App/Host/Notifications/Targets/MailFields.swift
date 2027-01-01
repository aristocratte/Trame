import ProxmoxKit
import SwiftUI

/// One's own address and its password: the rest follows for the usual providers.
struct SmtpFields: View {
    @Binding var draft: TargetDraft

    var body: some View {
        if case .smtp(let smtp) = draft.form.route {
            let provider = MailProvider(smtp.mail.sender)
            Field(title: "Votre adresse") { CheckedEntry(title: "Votre adresse", text: Binding { smtp.mail.sender } set: { draft.write(from: $0) }, prompt: "moi@example.org", check: draft.senderCheck) }
            Field(title: provider?.wantsOwnPassword == true ? "Mot de passe d’application" : "Mot de passe") {
                CheckedEntry(title: "Mot de passe", text: $draft.form.typed[NotificationSecrets.password], prompt: draft.prompt(for: NotificationSecrets.password, or: ""), check: .valid, isSecret: true)
            }
            .help(provider?.wantsOwnPassword == true ? "Votre fournisseur refuse le mot de passe habituel\u{00A0}: il en crée un pour cet usage, dans la sécurité du compte" : "")
            RecipientsField(draft: $draft)
            // Asked for when nobody can guess it, with the options otherwise.
            if provider == nil { SmtpServerField(draft: $draft) }
        }
    }
}

private struct SmtpServerField: View {
    @Binding var draft: TargetDraft

    var body: some View {
        if case .smtp(let smtp) = draft.form.route { Field(title: "Serveur d’envoi (SMTP)") { TextEntry(title: "Serveur d’envoi", text: Binding { smtp.server } set: { server in draft.editSmtp { $0.server = server.filter { !$0.isWhitespace } } }, prompt: "smtp.example.org") } }
    }
}

struct RecipientsField: View {
    @Binding var draft: TargetDraft
    var title = "Envoyer à"

    var body: some View {
        Field(title: title) { CheckedEntry(title: title, text: $draft.form.recipients, prompt: "moi@example.org", check: MailAddresses.check(draft.form.recipients)) }
    }
}

/// The accounts of the server that have an address, and any other address.
struct MailRecipients: View {
    @Binding var draft: TargetDraft
    let accounts: [Account]

    var body: some View {
        RecipientsField(draft: $draft)
        AccountsField(draft: $draft, accounts: accounts)
    }
}

private struct AccountsField: View {
    @Binding var draft: TargetDraft
    let accounts: [Account]

    var body: some View {
        let chosen = draft.form.route.mail?.accounts ?? []
        let names = accounts.filter { !$0.mail.isEmpty }.map(\.id.description)
        let all = names + chosen.filter { !names.contains($0) }
        if !all.isEmpty {
            Field(title: "Et aux comptes") {
                ToggleSet(choices: all.map { Choice($0, $0) }, selection: Binding { chosen } set: { accounts in draft.editMail { $0.accounts = accounts } })
            }
        }
    }
}

struct MailOptions: View {
    @Binding var draft: TargetDraft
    let accounts: [Account]

    var body: some View {
        FieldGrid {
            if case .smtp(let smtp) = draft.form.route {
                if MailProvider(smtp.mail.sender) != nil { SmtpServerField(draft: $draft) }
                Field(title: "Identifiant") { TextEntry(title: "Identifiant", text: Binding { smtp.user } set: { user in draft.editSmtp { $0.user = user } }, prompt: "Aucun") }
                Field(title: "Chiffrement") {
                    Segments(choices: [Choice(.tls, "TLS"), Choice(.startTLS, "STARTTLS"), Choice(.none, "Aucun")], selection: Binding { smtp.encryption } set: { encryption in draft.editSmtp { $0.encryption = encryption } })
                }
                Field(title: "Port") {
                    NumberEntry(title: "Port", value: Binding { smtp.port } set: { port in draft.editSmtp { $0.port = port } }, range: 1...65535, prompt: String(smtp.encryption.usualPort))
                }
                AccountsField(draft: $draft, accounts: accounts)
            } else {
                Field(title: "De") { TextEntry(title: "De", text: Binding { draft.form.route.mail?.sender ?? "" } set: { sender in draft.editMail { $0.sender = sender } }, prompt: "Comme le serveur") }
            }
            Field(title: "Nom de l’expéditeur") { TextEntry(title: "Nom de l’expéditeur", text: Binding { draft.form.route.mail?.author ?? "" } set: { author in draft.editMail { $0.author = author } }, prompt: "Proxmox VE") }
        }
    }
}

nonisolated extension TargetDraft {
    mutating func editMail(_ change: (inout NotificationTarget.Mail) -> Void) {
        switch form.route {
        case .mail(var mail):
            change(&mail)
            form.route = .mail(mail)
        case .smtp: editSmtp { change(&$0.mail) }
        case .gotify, .webhook: break
        }
    }

    mutating func editSmtp(_ change: (inout NotificationTarget.Smtp) -> Void) {
        guard case .smtp(var smtp) = form.route else { return }
        change(&smtp)
        form.route = .smtp(smtp)
    }

    /// An address says nearly everything: who signs in, where, and who reads it. What was chosen otherwise stays.
    mutating func write(from address: String) {
        guard case .smtp(let smtp) = form.route else { return }
        let old = smtp.mail.sender
        if form.recipients == old { form.recipients = address }
        editSmtp { smtp in
            if smtp.user == old { smtp.user = address }
            smtp.mail.sender = address
            if let provider = MailProvider(address) { (smtp.server, smtp.encryption, smtp.port) = (provider.server, provider.encryption, nil) } else if smtp.server == MailProvider(old)?.server { smtp.server = "" }
        }
    }
}

/// The mail server of a usual provider, known by the end of an address.
nonisolated struct MailProvider {
    let server: String
    var encryption = NotificationTarget.Smtp.Encryption.tls
    /// It wants a password made for this use, not the usual one.
    var wantsOwnPassword = false

    init?(_ address: String) {
        switch address.split(separator: "@").dropFirst().last?.lowercased() {
        case "gmail.com", "googlemail.com": (server, wantsOwnPassword) = ("smtp.gmail.com", true)
        case "icloud.com", "me.com", "mac.com": (server, encryption, wantsOwnPassword) = ("smtp.mail.me.com", .startTLS, true)
        case "yahoo.fr", "yahoo.com": (server, wantsOwnPassword) = ("smtp.mail.yahoo.com", true)
        case "orange.fr", "wanadoo.fr": server = "smtp.orange.fr"
        case "free.fr": server = "smtp.free.fr"
        case "sfr.fr", "neuf.fr": server = "smtp.sfr.fr"
        case "laposte.net": server = "smtp.laposte.net"
        default: return nil
        }
    }
}
