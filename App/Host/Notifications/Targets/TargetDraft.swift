import Foundation
import ProxmoxKit

/// What is typed about a destination, new or not.
nonisolated struct TargetDraft: Hashable {
    /// `nil` for a new one.
    let origin: NotificationTarget?
    var channel: Channel
    /// What goes there from the start. The rules say it afterwards.
    var start = Start.failedBackups
    private var typedName: String?
    /// One for each channel: going back to one that was left loses nothing.
    private var forms: [Channel: Form]

    /// What is asked of one channel.
    struct Form: Hashable {
        var route: NotificationTarget.Route
        /// What Proxmox never tells again, by name.
        var typed = NotificationSecrets()
        /// Mail addresses, as they are being typed.
        var recipients = ""
    }

    init(new channel: Channel) {
        (origin, self.channel) = (nil, channel)
        forms = Dictionary(uniqueKeysWithValues: Channel.allCases.map { ($0, Form(route: $0.route)) })
        // Whoever knows the topic reads it: nobody has to guess it.
        forms[.ntfy]?.typed["topic"] = "proxmox-" + String((0..<10).compactMap { _ in "abcdefghjkmnpqrstuvwxyz23456789".randomElement() })
    }

    init(_ target: NotificationTarget) {
        (origin, channel, typedName) = (target, target.channel, target.title)
        forms = [target.channel: Form(route: target.route, recipients: target.route.mail?.addresses.joined(separator: ", ") ?? "")]
    }

    var form: Form {
        get { forms[channel] ?? Form(route: channel.route) }
        set { forms[channel] = newValue }
    }

    var name: String {
        get { typedName ?? channel.usualName }
        // A field says what it holds as soon as it is entered: nothing has been chosen yet.
        set { if newValue != name { typedName = newValue } }
    }

    /// The ready-made webhook it is, unless it is written by hand.
    var recipe: WebhookRecipe? {
        get { if channel != .webhook, case .webhook(let webhook) = form.route { WebhookRecipe(webhook) } else { nil } }
        set { if let newValue { form.route = .webhook(newValue.webhook) } }
    }

    /// The same webhook, to be written by hand from now on.
    mutating func openByHand() {
        var opened = form
        opened.typed = secrets
        (channel, forms[.webhook]) = (.webhook, opened)
    }

    // What is sent

    func target(among plan: NotificationPlan) -> NotificationTarget {
        var target = NotificationTarget(origin?.id ?? plan.freeName(for: name), route, origin: origin?.origin ?? .own)
        // Proxmox knows its own by its words: they stay as long as nobody chose others.
        target.comment = name == origin?.title ? origin?.comment ?? "" : name
        target.isOn = origin?.isOn ?? true
        return target
    }

    var route: NotificationTarget.Route {
        let addresses = MailAddresses.read(form.recipients) ?? []
        switch form.route {
        case .mail(var mail):
            mail.addresses = addresses
            return .mail(mail)
        case .smtp(var smtp):
            smtp.mail.addresses = addresses
            return .smtp(smtp)
        case .gotify(let server): return .gotify(server: server.withoutEndSlash)
        case .webhook(let webhook):
            guard var recipe = WebhookRecipe(webhook), case .ntfy(let server, let hasToken) = recipe.service else { return .webhook(webhook) }
            recipe.service = .ntfy(server: server.withoutEndSlash, hasToken: hasToken)
            return .webhook(recipe.webhook)
        }
    }

    /// Discord and Slack give a whole address: only the end of it is secret, and sent.
    var secrets: NotificationSecrets {
        var secrets = form.typed
        if let service = recipe?.service, let secret = service.secret(in: secrets[NotificationSecrets.token]) { secrets[NotificationSecrets.token] = secret }
        return secrets
    }

    // What goes there from the start

    enum Start: CaseIterable, Hashable {
        case failedBackups, failures, everything, nothing

        func rule(to target: NotificationTarget, among plan: NotificationPlan) -> NotificationRule? {
            var draft = NotificationRuleDraft(telling: [.failedBackup], to: target.id, among: plan)
            switch self {
            case .failedBackups: break
            case .failures: draft.rule.conditions = [.severity([.warning, .error])]
            case .everything: draft.rule.conditions = []
            case .nothing: return nil
            }
            return draft.finished(among: plan)
        }
    }
}

nonisolated extension NotificationTarget.Route {
    /// For the two that are mails.
    var mail: NotificationTarget.Mail? {
        switch self {
        case .mail(let mail): mail
        case .smtp(let smtp): smtp.mail
        case .gotify, .webhook: nil
        }
    }
}

nonisolated extension NotificationPlan {
    /// `Téléphone de Paul` makes `telephone-de-paul`, and `telephone-de-paul-2` when that is taken: targets and rules share their names.
    func freeName(for words: String) -> String {
        let taken = Set(targets.map(\.id) + rules.map(\.id))
        let spelled = SnapshotName.spelled(words).lowercased().drop { !$0.isLetter }.prefix(28)
        let name = spelled.count < 2 ? "destination" : String(spelled)
        return ([name] + (2...taken.count + 2).map { "\(name)-\($0)" }).first { !taken.contains($0) } ?? name
    }
}

nonisolated extension String {
    fileprivate var withoutEndSlash: String { hasSuffix("/") ? String(dropLast()) : self }
}

/// Several mail addresses on one line, however they are separated.
nonisolated enum MailAddresses {
    /// `nil` when one of them is not whole.
    static func read(_ text: String) -> [String]? {
        let addresses = text.split { $0 == "," || $0 == ";" || $0.isWhitespace }.map(String.init)
        return addresses.allSatisfy { $0.wholeMatch(of: /[^@]+@[^@]+/) != nil } ? addresses : nil
    }

    static func check(_ text: String, isAlone: Bool = false) -> TypingCheck {
        guard let addresses = read(text) else { return .unfinished("Une adresse complète, comme moi@example.org") }
        return addresses.isEmpty ? .empty : isAlone && addresses.count > 1 ? .wrong("Une seule adresse") : .valid
    }
}
