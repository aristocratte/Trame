/// Where the server can send what it has to say.
public struct NotificationTarget: Hashable, Sendable, Identifiable {
    /// `telephone`: a letter, then letters, digits, hyphens and underscores, 32 at most. Proxmox never changes it, and no rule can have the same.
    public var id: String
    /// What people call it: `Téléphone`
    public var comment = ""
    public var isOn = true
    public var route: Route
    public var origin: NotificationOrigin

    /// How it gets there.
    public enum Route: Hashable, Sendable {
        /// By the mail of the server itself.
        case mail(Mail)
        case smtp(Smtp)
        /// `https://gotify.example.com`
        case gotify(server: String)
        case webhook(Webhook)
    }

    public struct Mail: Hashable, Sendable {
        /// Accounts of the server, `root@pam`, written to at the address each of them has.
        public var accounts: [String] = []
        public var addresses: [String] = []
        /// Empty: what the server is set to.
        public var sender = ""
        /// `Proxmox VE` when it is empty.
        public var author = ""

        public init() {}
    }

    /// The mail server of a provider.
    public struct Smtp: Hashable, Sendable {
        public var server = ""
        /// `nil`: the usual one of the encryption.
        public var port: Int?
        public var encryption = Encryption.tls
        /// Empty when it lets anybody send.
        public var user = ""
        /// Its sender cannot be empty.
        public var mail = Mail()

        public enum Encryption: String, CaseIterable, Hashable, Sendable {
            case tls
            case startTLS = "starttls"
            case none = "insecure"

            public var usualPort: Int {
                switch self {
                case .tls: 465
                case .startTLS: 587
                case .none: 25
                }
            }
        }

        public init() {}
    }

    /// What Proxmox calls the ways it knows. Before version 8.3, there is no webhook.
    public enum Kind: String, CaseIterable, Hashable, Sendable { case sendmail, smtp, gotify, webhook }

    public init(_ id: String, _ route: Route, origin: NotificationOrigin = .own) { (self.id, self.route, self.origin) = (id, route, origin) }

    public var kind: Kind {
        switch route {
        case .mail: .sendmail
        case .smtp: .smtp
        case .gotify: .gotify
        case .webhook: .webhook
        }
    }
}

/// Who made a target or a rule.
public enum NotificationOrigin: String, Hashable, Sendable {
    case own = "user-created"
    /// Proxmox, and it is as it was.
    case builtIn = "builtin"
    /// Proxmox, and it has been changed since. Removing it puts it back.
    case changedBuiltIn = "modified-builtin"
}

/// What is typed once and never told again: the token of a server, the password of a mailbox, the secrets of a webhook.
public struct NotificationSecrets: Hashable, Sendable, Concealed {
    public static let (token, password) = ("token", "password")
    private var typed: [String: String] = [:]

    public init() {}

    /// Empty for one that was not typed: what the server has stays.
    public subscript(name: String) -> String {
        get { typed[name] ?? "" }
        set { typed[name] = newValue.isEmpty ? nil : newValue }
    }

    public var isEmpty: Bool { typed.isEmpty }
    public var description: String { typed.keys.sorted().joined(separator: ", ") }
}

extension NotificationTarget {
    init(_ entry: Payload, _ kind: Kind) throws(ProxmoxError) {
        func text(_ name: String) throws(ProxmoxError) -> String { try entry[name].decodeIfPresent() ?? "" }
        func mail() throws(ProxmoxError) -> Mail {
            var mail = Mail()
            (mail.accounts, mail.addresses) = (try entry["mailto-user"].texts(), try entry["mailto"].texts())
            (mail.sender, mail.author) = (try text("from-address"), try text("author"))
            return mail
        }
        let route: Route
        switch kind {
        case .sendmail: route = .mail(try mail())
        case .gotify: route = .gotify(server: try entry["server"].decode())
        case .webhook: route = .webhook(try Webhook(entry))
        case .smtp:
            var smtp = Smtp()
            (smtp.server, smtp.port, smtp.user, smtp.mail) = (try entry["server"].decode(), try entry["port"].decodeIfPresent(), try text("username"), try mail())
            smtp.encryption = Smtp.Encryption(rawValue: try text("mode")) ?? .tls
            route = .smtp(smtp)
        }
        self.init(try entry["name"].decode(), route, origin: try NotificationOrigin(entry))
        (comment, isOn) = (try text("comment"), try entry["disable"].decodeIfPresent() != true)
    }

    /// With the secrets that were typed, and the names of those the server keeps.
    func options(with secrets: NotificationSecrets = NotificationSecrets()) -> NotificationOptions {
        var options = NotificationOptions()
        options.set("comment", comment)
        options.set("disable", isOn ? nil : "1")
        func fill(_ mail: Mail) {
            options.set("mailto-user", mail.accounts)
            options.set("mailto", mail.addresses)
            options.set("from-address", mail.sender)
            options.set("author", mail.author)
        }
        switch route {
        case .mail(let mail): fill(mail)
        case .smtp(let smtp):
            fill(smtp.mail)
            options.set("server", smtp.server)
            options.set("port", smtp.port.map(String.init))
            options.set("mode", smtp.encryption.rawValue)
            options.set("username", smtp.user)
            if !smtp.user.isEmpty { options.keep(NotificationSecrets.password, secrets[NotificationSecrets.password]) }
        case .gotify(let server):
            options.set("server", server)
            options.keep(NotificationSecrets.token, secrets[NotificationSecrets.token])
        case .webhook(let webhook): webhook.fill(&options, with: secrets)
        }
        return options
    }
}
