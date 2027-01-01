extension ProxmoxClient {
    private static let notifications = ["cluster", "notifications"]

    /// Everything the server has been told about telling.
    public func notificationPlan() async throws(ProxmoxError) -> NotificationPlan {
        var plan = NotificationPlan()
        for entry in try await api.call(.get, Self.notifications + ["endpoints"]).elements() {
            guard let kind = NotificationTarget.Kind(rawValue: try entry["name"].decode()) else { continue }
            plan.kinds.insert(kind)
            plan.targets += try await api.call(.get, Self.notifications + ["endpoints", kind.rawValue]).elements().map { entry throws(ProxmoxError) in try NotificationTarget(entry, kind) }
        }
        plan.rules = try await api.call(.get, Self.notifications + ["matchers"]).elements().map(NotificationRule.init)
        // Only there to choose from: a server that cannot tell them can still be set.
        let values = try? await api.call(.get, Self.notifications + ["matcher-field-values"]).elements()
        plan.values = (values ?? []).compactMap { value in
            guard let field = String(loose: value["field"].value), let text = String(loose: value["value"].value) else { return nil }
            return .init(field: field, text: text, comment: String(loose: value["comment"].value) ?? "")
        }
        plan.sort()
        return plan
    }

    public func add(_ target: NotificationTarget, secrets: NotificationSecrets) async throws(ProxmoxError) {
        var parameters = target.options(with: secrets).creation
        parameters["name"] = target.id
        try await api.call(.post, Self.notifications + ["endpoints", target.kind.rawValue], parameters)
    }

    /// Only sends what differs, and the secrets that were typed.
    public func change(_ target: NotificationTarget, to new: NotificationTarget, secrets: NotificationSecrets) async throws(ProxmoxError) {
        let change = new.options(with: secrets).change(from: target.options())
        if !change.isEmpty { try await api.call(.put, Self.path(of: target), change) }
    }

    /// Proxmox keeps one that a rule leads to. Its own comes back as it was.
    public func remove(_ target: NotificationTarget) async throws(ProxmoxError) { try await api.call(.delete, Self.path(of: target)) }

    /// Sends a trial, whether the target is on or not. Returns once it has left, and throws why it did not.
    public func test(_ target: NotificationTarget.ID) async throws(ProxmoxError) { try await api.call(.post, Self.notifications + ["targets", target, "test"]) }

    public func add(_ rule: NotificationRule) async throws(ProxmoxError) {
        var parameters = rule.options.creation
        parameters["name"] = rule.id
        try await api.call(.post, Self.notifications + ["matchers"], parameters)
    }

    public func change(_ rule: NotificationRule, to new: NotificationRule) async throws(ProxmoxError) {
        let change = new.options.change(from: rule.options)
        if !change.isEmpty { try await api.call(.put, Self.notifications + ["matchers", rule.id], change) }
    }

    /// Proxmox's own comes back as it was.
    public func remove(_ rule: NotificationRule) async throws(ProxmoxError) { try await api.call(.delete, Self.notifications + ["matchers", rule.id]) }

    private static func path(of target: NotificationTarget) -> [String] { notifications + ["endpoints", target.kind.rawValue, target.id] }
}
