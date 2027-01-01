import Foundation
import ProxmoxKit

/// What is wrong with what is typed about a destination, before Proxmox sees it.
nonisolated extension TargetDraft {
    func isReady(among plan: NotificationPlan) -> Bool { nameCheck(among: plan) == .valid && isFilled && self != origin.map { TargetDraft($0) } }

    func nameCheck(among plan: NotificationPlan) -> TypingCheck {
        if name.isEmpty { return .empty }
        return plan.targets.contains { $0.title == name && $0.id != origin?.id } ? .wrong("Ce nom est déjà pris") : .valid
    }

    private var isFilled: Bool {
        switch form.route {
        case .mail: hasRecipient
        case .smtp(let smtp): senderCheck == .valid && !smtp.server.isEmpty && hasRecipient && (smtp.user.isEmpty || isKnown(NotificationSecrets.password))
        case .gotify(let server): Self.address(server) == .valid && isKnown(NotificationSecrets.token)
        case .webhook(let webhook):
            if let recipe { serverCheck.isAcceptable && webhook.secrets.allSatisfy { isKnown($0) && secretCheck($0, of: recipe).isAcceptable } } else {
                Self.address(webhook.address) == .valid && webhook.headers.allSatisfy { $0.nameFlaw == nil } && webhook.secrets.allSatisfy { !$0.isEmpty && isKnown($0) }
                    && Set(webhook.secrets).count == webhook.secrets.count && (webhook.flaw?.isForgivable ?? true)
            }
        }
    }

    private var hasRecipient: Bool {
        switch MailAddresses.check(form.recipients) {
        case .valid: true
        case .empty: form.route.mail?.accounts.isEmpty == false
        case .unfinished, .wrong: false
        }
    }

    /// Typed, or already on the server.
    private func isKnown(_ secret: String) -> Bool { !form.typed[secret].isEmpty || isKept(secret) }

    /// Whether the server has it: left empty, it stays.
    func isKept(_ secret: String) -> Bool {
        switch origin?.route {
        case .smtp(let smtp): !smtp.user.isEmpty
        case .gotify: true
        case .webhook(let webhook): webhook.secrets.contains(secret)
        case .mail, nil: false
        }
    }

    var senderCheck: TypingCheck {
        if case .smtp(let smtp) = form.route { MailAddresses.check(smtp.mail.sender, isAlone: true) } else { .valid }
    }

    /// Of ntfy, or of nothing.
    var serverCheck: TypingCheck {
        if case .ntfy(let server, _) = recipe?.service { Self.address(server) == .empty ? .unfinished("Une adresse, comme https://ntfy.sh") : Self.address(server) } else { .valid }
    }

    func secretCheck(_ name: String, of recipe: WebhookRecipe) -> TypingCheck {
        let text = form.typed[name]
        if text.isEmpty { return .empty }
        return switch (recipe.service, name) {
        case (.discord, _): recipe.service.secret(in: text) != nil ? .valid : .unfinished("L’adresse entière, qui commence par https://discord.com/api/webhooks/")
        case (.slack, _): recipe.service.secret(in: text) != nil ? .valid : .unfinished("L’adresse entière, qui commence par https://hooks.slack.com/services/")
        case (.ntfy, "topic"): text.wholeMatch(of: /[A-Za-z0-9_-]{1,64}/) != nil ? .valid : .wrong("Lettres sans accent, chiffres et tirets, 64 au plus")
        case (.telegram, "chat"): text.wholeMatch(of: /-?[0-9]+|@[A-Za-z0-9_]+/) != nil ? .valid : .unfinished("Un nombre, ou @ et le nom d’un canal")
        case (.telegram, _): text.wholeMatch(of: /[0-9]+:[A-Za-z0-9_-]{20,}/) != nil ? .valid : .unfinished("Un nombre, deux-points, et une suite de lettres")
        case (.ntfy, _): text.contains(where: \.isWhitespace) ? .wrong("Sans espace") : .valid
        }
    }

    /// `https://gotify.example.com`, with whatever follows.
    static func address(_ text: String) -> TypingCheck {
        if text.isEmpty { return .empty }
        if text.wholeMatch(of: /https?:\/\/[A-Za-z0-9._\-\[\]:]+(\/.*)?/) != nil { return .valid }
        return "https://".hasPrefix(text) || "http://".hasPrefix(text) ? .unfinished("Une adresse complète, comme https://example.org") : .wrong("Une adresse commence par https:// ou http://")
    }
}

nonisolated extension Webhook.Header {
    var nameFlaw: String? { name.wholeMatch(of: /[A-Za-z0-9!#$%&'*+.^_`|~-]+/) != nil ? nil : "Sans espace ni accent" }
}

nonisolated extension Webhook {
    /// What would keep it from leaving.
    var flaw: MessageTemplate.Flaw? {
        do throws(MessageTemplate.Flaw) { _ = try filled(for: .failedBackup(of: "web", on: "pve", at: .now)) } catch { return error }
        return nil
    }
}

nonisolated extension MessageTemplate.Flaw {
    /// Proxmox may understand what this app does not.
    var isForgivable: Bool { if case .elaborate = self { true } else { false } }

    var words: String {
        switch self {
        case .unclosed(let text): "\(text) n’est pas fermé"
        case .unknownValue(let name): name.hasPrefix("secrets.") ? "Il manque le secret \(name.dropFirst(8))" : "\(name) n’existe pas dans une notification"
        case .unknownHelper(let name): "Proxmox ne connaît pas \(name)"
        case .elaborate(let text): "\(text)\u{00A0}: pas d’aperçu possible, l’essai dira si Proxmox le comprend"
        }
    }
}
