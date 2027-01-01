import ProxmoxKit

/// What a destination is to people. To Proxmox, the first four are webhooks.
nonisolated enum Channel: CaseIterable, Hashable {
    case ntfy, discord, telegram, slack, gotify, smtp, mail, webhook

    init(_ route: NotificationTarget.Route) {
        self = switch route {
        case .mail: .mail
        case .smtp: .smtp
        case .gotify: .gotify
        case .webhook(let webhook):
            switch WebhookRecipe(webhook)?.service {
            case .ntfy: .ntfy
            case .discord: .discord
            case .slack: .slack
            case .telegram: .telegram
            case nil: .webhook
            }
        }
    }

    /// Filled in as well as it can be before anything is typed.
    var route: NotificationTarget.Route {
        switch self {
        case .ntfy: .webhook(WebhookRecipe(.ntfy(server: "https://ntfy.sh", hasToken: false)).webhook)
        case .discord: .webhook(WebhookRecipe(.discord).webhook)
        case .slack: .webhook(WebhookRecipe(.slack).webhook)
        case .telegram: .webhook(WebhookRecipe(.telegram).webhook)
        case .gotify: .gotify(server: "")
        case .smtp: .smtp(.init())
        case .mail: .mail(.init())
        case .webhook: .webhook(Webhook(headers: [.init("Content-Type", "application/json")], body: "{\n  \"title\": \"{{ escape title }}\",\n  \"text\": \"{{ escape message }}\"\n}"))
        }
    }

    var kind: NotificationTarget.Kind {
        switch self {
        case .mail: .sendmail
        case .smtp: .smtp
        case .gotify: .gotify
        case .ntfy, .discord, .slack, .telegram, .webhook: .webhook
        }
    }

    var title: String {
        switch self {
        case .ntfy: "ntfy"
        case .discord: "Discord"
        case .slack: "Slack"
        case .telegram: "Telegram"
        case .gotify: "Gotify"
        case .smtp: "Mail"
        case .mail: "Mail du serveur"
        case .webhook: "Webhook"
        }
    }

    /// What it is called until somebody finds better.
    var usualName: String { self == .ntfy ? "Téléphone" : title }

    var symbol: String {
        switch self {
        case .ntfy: "iphone.radiowaves.left.and.right"
        case .discord: "bubble.left.and.bubble.right"
        case .slack: "number"
        case .telegram: "paperplane"
        case .gotify: "bell.badge"
        case .smtp: "envelope"
        case .mail: "server.rack"
        case .webhook: "link"
        }
    }

    var help: String {
        switch self {
        case .ntfy: "Une app gratuite pour iPhone et Android, sans compte"
        case .discord: "Dans un salon Discord"
        case .slack: "Dans un canal Slack"
        case .telegram: "Par un bot Telegram"
        case .gotify: "Par votre serveur Gotify"
        case .smtp: "Par votre fournisseur, comme Gmail ou Orange (SMTP)"
        case .mail: "Envoyé par le serveur lui-même (sendmail). Depuis une box, il finit souvent dans les indésirables."
        case .webhook: "N’importe quelle adresse web, avec une requête écrite à la main"
        }
    }
}

nonisolated extension NotificationPlan {
    /// Those this server can send through. Before version 8.3, it knows no webhook.
    var channels: [Channel] { Channel.allCases.filter { kinds.contains($0.kind) } }
}

nonisolated extension NotificationTarget {
    var channel: Channel { Channel(route) }

    /// What people call it. Proxmox describes its own in English.
    var title: String {
        if origin != .own, comment.hasPrefix("Send mails to root@pam") { return "Mail de root" }
        return comment.isEmpty ? id : comment
    }

    /// Where it goes, without anything secret: `ntfy.sh`, `moi@example.com`
    ///
    /// - Parameter accounts: those of the server, each with the address it has.
    func place(knowing accounts: [Account]) -> String {
        switch route {
        case .mail, .smtp:
            let mail = route.mail ?? .init()
            return (mail.accounts.map { id in accounts.first { $0.id.description == id && !$0.mail.isEmpty }?.mail ?? id } + mail.addresses).joined(separator: ", ")
        case .gotify(let server): return Self.host(of: server)
        case .webhook(let webhook): return Self.host(of: webhook.address)
        }
    }

    private static func host(of address: String) -> String { address.split(separator: "/", omittingEmptySubsequences: true).dropFirst(address.contains("://") ? 1 : 0).first.map(String.init) ?? "" }
}
