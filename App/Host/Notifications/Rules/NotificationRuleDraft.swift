import ProxmoxKit

/// What is typed about a rule, new or not.
nonisolated struct NotificationRuleDraft: Hashable {
    /// `nil` for a new one.
    let origin: NotificationRule?
    /// A new one has no name before it is sent.
    var rule: NotificationRule

    init(_ rule: NotificationRule) { (origin, self.rule) = (rule, rule) }

    /// One that tells of these events, and of nothing else when it can be said.
    ///
    /// - Parameter target: `nil` for the one that is most likely to be read, somebody's own.
    init(telling events: [NotificationEvent], to target: NotificationTarget.ID? = nil, among plan: NotificationPlan) {
        (origin, rule) = (nil, NotificationRule(""))
        // Proxmox's own come last.
        rule.targets = (target ?? plan.targets.first(where: \.isOn)?.id).map { [$0] } ?? []
        rule[field: "type"] = EventKind.known.map(\.id).filter { type in events.contains { $0.type == type } }
        // Backups are the only ones that go well or not.
        let severities = Set(events.map(\.severity))
        if severities.count == 1 { rule.severities = severities }
    }

    func finished(among plan: NotificationPlan) -> NotificationRule {
        var rule = rule
        if origin == nil { rule.id = plan.freeName(for: "regle \(rule.targets.first ?? "")") }
        return rule
    }

    var isReady: Bool {
        rule != origin && !rule.targets.isEmpty && rule.conditions.allSatisfy { condition in
            switch condition {
            case .severity(let severities): !severities.isEmpty
            case .field(_, .among(let values)): !values.isEmpty
            case .field(_, .pattern(let pattern)): Self.check(pattern: pattern) == .valid
            // What Proxmox takes and this does not read can stay.
            case .hours(let text): NotificationHours(text) != nil || text == origin?.hours
            case .expression: true
            }
        }
    }

    static func check(pattern: String) -> TypingCheck { pattern.isEmpty ? .empty : (try? Regex(pattern)) != nil ? .valid : .unfinished("Une expression régulière, comme ^backup-") }
}

nonisolated extension NotificationRule {
    /// The values one condition lets through. `nil`: whatever they are.
    subscript(field name: String) -> [String]? {
        get { conditions.lazy.compactMap { if case .field(name, .among(let values)) = $0 { values } else { nil } }.first }
        set { replace(newValue.map { .field(name, .among($0)) }) { if case .field(name, .among) = $0 { true } else { false } } }
    }

    /// `nil`: whatever it is.
    var severities: Set<NotificationSeverity>? {
        get { conditions.lazy.compactMap { if case .severity(let severities) = $0 { severities } else { nil } }.first }
        set { replace(newValue.map(Condition.severity)) { if case .severity = $0 { true } else { false } } }
    }

    /// `nil`: at any time.
    var hours: String? {
        get { conditions.lazy.compactMap { if case .hours(let text) = $0 { text } else { nil } }.first }
        set { replace(newValue.map(Condition.hours)) { if case .hours = $0 { true } else { false } } }
    }

    private mutating func replace(_ new: Condition?, _ isIt: (Condition) -> Bool) {
        switch (conditions.firstIndex(where: isIt), new) {
        case (let index?, let new?): conditions[index] = new
        case (let index?, nil): conditions.remove(at: index)
        case (nil, let new?): conditions.append(new)
        case (nil, nil): break
        }
    }
}
