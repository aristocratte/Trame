import Observation
import ProxmoxKit
import SwiftUI

/// What can be open over the page. Each holds what was typed in it, to be opened again when Proxmox refuses it.
enum NotificationsSheet: Identifiable {
    case target(TargetDraft)
    case rule(NotificationRuleDraft)
    case metrics(MetricDraft)

    var id: String {
        switch self {
        case .target(let draft): "target \(draft.origin?.id ?? "")"
        case .rule(let draft): "rule \(draft.origin?.id ?? "")"
        case .metrics(let draft): "metrics \(draft.origin?.id ?? "")"
        }
    }
}

/// What the server tells, to whom, and whether it gets there.
@Observable
final class NotificationsDesk {
    struct Content: Sendable {
        var plan: NotificationPlan
        /// Those that can be written to by their name.
        var accounts: [Account]
        /// The scheduled backups that tell what became of them without asking the rules.
        var strays: [BackupJob]
    }

    /// What became of the last trial of a target.
    enum Trial: Hashable {
        case running
        case left(Date)
        case failed
    }

    struct Refusal {
        let reason: String
        /// Where it can be corrected. `nil` when there is nothing to correct.
        var sheet: NotificationsSheet?
    }

    private(set) var content: Reading<Content> = .pending
    private(set) var metrics: Reading<[MetricServer]> = .pending
    private(set) var trials: [NotificationTarget.ID: Trial] = [:]
    var sheet: NotificationsSheet?
    var refusal: Refusal?
    private let parts: ServerParts

    init(_ session: ServerSession) { parts = session.link.parts }

    func load() async {
        let parts = parts
        async let content = Reading { () async throws(ProxmoxError) in
            async let accounts = try? parts.accounts.accounts().users
            async let jobs = try? parts.backupJobs.backupJobs()
            return Content(plan: try await parts.notifications.notificationPlan(), accounts: await accounts ?? [], strays: (await jobs ?? []).filter(\.goesAstray))
        }
        async let metrics = Reading { () async throws(ProxmoxError) in try await parts.notifications.metricServers() }
        let readings = await (content, metrics)
        if Task.isCancelled { return }
        withAnimation(Motion.layout) { (self.content, self.metrics) = (readings.0.over(self.content), readings.1.over(self.metrics)) }
    }

    /// Does one thing, then reads again.
    ///
    /// - Parameter sheet: where it was typed.
    func ask(from sheet: NotificationsSheet? = nil, _ request: @escaping (ServerParts) async throws(ProxmoxError) -> Void) {
        refusal = nil
        Task {
            do throws(ProxmoxError) { try await request(parts) } catch { refuse(error.explanation, from: sheet) }
            await load()
        }
    }

    /// A new one comes with the rule that leads there, and is tried at once.
    func save(_ draft: TargetDraft, among plan: NotificationPlan) {
        let (target, link) = (draft.target(among: plan), parts.notifications)
        refusal = nil
        Task {
            do throws(ProxmoxError) {
                if let origin = draft.origin { try await link.change(origin, to: target, secrets: draft.secrets) } else { try await link.add(target, secrets: draft.secrets) }
            } catch { return refuse(error.explanation, from: .target(draft)) }
            // From here on it is there: nothing of it has to be typed again.
            if draft.origin == nil, let rule = draft.start.rule(to: target, among: plan) {
                do throws(ProxmoxError) { try await link.add(rule) } catch {
                    refuse(error.explanation)
                    return await load()
                }
            }
            await load()
            // What had not left may leave now. What had was sent otherwise.
            if draft.origin == nil || trials[target.id] == .failed { test(target) } else { trials[target.id] = nil }
        }
    }

    func test(_ target: NotificationTarget) {
        if trials[target.id] == .running { return }
        withAnimation(Motion.state) { (trials[target.id], refusal) = (.running, nil) }
        Task {
            let outcome: Trial
            do throws(ProxmoxError) {
                try await parts.notifications.test(target.id)
                outcome = .left(.now)
            } catch {
                outcome = .failed
                refuse("L’essai \(target.title.withDe) n’est pas parti\u{00A0}: \(error.explanation)", from: .target(TargetDraft(target)))
            }
            withAnimation(Motion.state) { trials[target.id] = outcome }
        }
    }

    /// Proxmox keeps a target that a rule leads to: the rules let go of it first, and one that led nowhere else goes with it.
    func remove(_ target: NotificationTarget, from plan: NotificationPlan) {
        ask { parts throws(ProxmoxError) in
            let link = parts.notifications
            for rule in plan.rules where rule.targets.contains(target.id) {
                var new = rule
                new.targets.removeAll { $0 == target.id }
                if new.targets.isEmpty, rule.origin == .own { try await link.remove(rule) } else { try await link.change(rule, to: new) }
            }
            try await link.remove(target)
        }
    }

    private func refuse(_ reason: String, from sheet: NotificationsSheet? = nil) {
        withAnimation(Motion.state) { refusal = Refusal(reason: reason, sheet: sheet) }
    }
}

nonisolated extension BackupJob {
    /// Its result goes by a mail of its own, or nowhere, whatever the rules say.
    var goesAstray: Bool {
        switch notice {
        case .automatic: !recipients.isEmpty
        case .mail, .nobody: true
        case .notifications: false
        }
    }
}
