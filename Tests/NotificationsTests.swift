import Foundation
import ProxmoxKit
import Testing
@testable import Trame

/// The page, on the copy of the server.
struct NotificationsTests {
    private let session = ServerSession(name: "aris", link: RecordedLink(pace: 0))
    private var link: any NotificationsLink { session.link.parts.notifications }

    private func desk() async -> NotificationsDesk {
        let desk = NotificationsDesk(session)
        await desk.load()
        return desk
    }

    private func settled(_ desk: NotificationsDesk, until isDone: (NotificationsDesk) -> Bool) async throws {
        for _ in 0..<200 where !isDone(desk) { try await Task.sleep(for: .milliseconds(10)) }
        #expect(isDone(desk))
    }

    private func sentences(_ plan: NotificationPlan) -> [String] { plan.rules.map { plan.sentence(for: $0) } }

    @Test func `the phone hears of the backups that fail as soon as the first sheet is confirmed`() async throws {
        let desk = await desk()
        let plan = try #require(desk.content.value?.plan)
        #expect(sentences(plan) == ["Tout va à Mail de root"])
        let draft = TargetDraft(new: .ntfy)
        #expect(draft.isReady(among: plan) && draft.form.typed["topic"].count > 12)
        desk.save(draft, among: plan)
        try await settled(desk) { if case .left = $0.trials["telephone"] { true } else { false } }
        let told = try await link.notificationPlan()
        #expect(told.targets.map(\.title) == ["Téléphone", "Mail de root"] && told.targets.map(\.id) == ["telephone", "mail-to-root"])
        #expect(sentences(told) == ["Les sauvegardes qui échouent vont à Téléphone", "Tout va à Mail de root"])
        #expect(desk.refusal == nil)
        // A second phone does not take the place of the first.
        #expect(!TargetDraft(new: .ntfy).isReady(among: told) && told.freeName(for: "Téléphone") == "telephone-2")
    }

    @Test func `a trial that does not leave says why, and opens what can be corrected`() async throws {
        let desk = await desk()
        var draft = TargetDraft(new: .ntfy)
        draft.recipe?.service = .ntfy(server: "https://ntfy.invalid/", hasToken: false)
        desk.save(draft, among: try #require(desk.content.value?.plan))
        try await settled(desk) { $0.trials["telephone"] == .failed }
        let refusal = try #require(desk.refusal)
        #expect(refusal.reason.hasPrefix("L’essai de Téléphone n’est pas parti\u{00A0}: Could not test target") && !refusal.reason.contains(draft.form.typed["topic"]))
        guard case .target(let again) = refusal.sheet else { Issue.record("nothing to correct"); return }
        // The bar at the end is gone, and the topic is not told again.
        #expect(again.recipe?.service == .ntfy(server: "https://ntfy.invalid", hasToken: false) && again.secrets.isEmpty && again.isKept("topic"))
        var corrected = again
        corrected.recipe?.service = .ntfy(server: "https://ntfy.sh", hasToken: false)
        desk.save(corrected, among: try #require(desk.content.value?.plan))
        try await settled(desk) { if case .left = $0.trials["telephone"] { true } else { false } }
    }

    @Test func `a destination goes with the rule that only led to it`() async throws {
        let desk = await desk()
        desk.save(TargetDraft(new: .ntfy), among: try #require(desk.content.value?.plan))
        try await settled(desk) { $0.trials["telephone"] != nil && $0.trials["telephone"] != .running }
        // Everything goes to both.
        var plan = try await link.notificationPlan()
        var shared = plan.rules[1]
        shared.targets.append("telephone")
        try await link.change(plan.rules[1], to: shared)
        plan = try await link.notificationPlan()
        #expect(sentences(plan)[1] == "Tout va à Mail de root et Téléphone" && plan.rules[1].origin == .changedBuiltIn)
        await #expect(throws: ProxmoxError.rejected("cannot delete 'telephone', referenced by: default-matcher, regle-telephone")) { try await link.remove(plan.targets[0]) }
        desk.remove(plan.targets[0], from: plan)
        try await settled(desk) { $0.content.value?.plan.targets.count == 1 }
        #expect(try await sentences(link.notificationPlan()) == ["Tout va à Mail de root"])
    }

    @Test func `what Proxmox made comes back as it was`() async throws {
        let plan = try await link.notificationPlan()
        var (mail, rule) = (plan.targets[0], plan.rules[0])
        (mail.isOn, rule.targets) = (false, [])
        try await link.change(plan.targets[0], to: mail, secrets: NotificationSecrets())
        try await link.change(plan.rules[0], to: rule)
        let changed = try await link.notificationPlan()
        #expect(changed.targets[0].origin == .changedBuiltIn && sentences(changed) == ["Tout ne va nulle part"])
        #expect(NotificationEvent.possible(among: ["aris"]).allSatisfy { changed.audience(of: $0, on: ["aris"]) == .nobody })
        try await link.remove(changed.targets[0])
        try await link.remove(changed.rules[0])
        #expect(try await link.notificationPlan() == plan)
    }

    @Test func `a scheduled backup that writes its own mails is found out`() {
        var job = BackupJob(machines: .all(except: []), destination: .storage("local"), schedule: "02:30")
        #expect(!job.goesAstray)
        job.recipients = "moi@example.org"
        #expect(job.goesAstray)
        job.notice = .notifications
        #expect(!job.goesAstray)
    }

    @Test func `a database that nobody finds is not kept`() async throws {
        var draft = MetricDraft()
        (draft.name, draft.server) = ("maison", "influx.invalid")
        #expect(draft.isReady(besides: []) && !draft.isReady(besides: ["maison"]) && draft.finished.port == 8086)
        await #expect(throws: ProxmoxError.self) { try await link.add(draft.finished, token: "") }
        draft.server = "influx.lan"
        try await link.add(draft.finished, token: "")
        #expect(try await link.metricServers().map(\.id) == ["maison"])
    }
}

struct NotificationWordsTests {
    private func sentence(_ conditions: [NotificationRule.Condition], isAnyEnough: Bool = false, isInverted: Bool = false) -> String {
        var (plan, rule) = (NotificationPlan(), NotificationRule("regle"))
        plan.targets = [NotificationTarget("telephone", .gotify(server: ""))]
        plan.values = [.init(field: "job-id", text: "backup-1", comment: "Chaque nuit")]
        (rule.conditions, rule.isAnyEnough, rule.isInverted, rule.targets) = (conditions, isAnyEnough, isInverted, ["telephone"])
        return plan.sentence(for: rule)
    }

    @Test func `a rule is said as a sentence`() {
        let backups = NotificationRule.Condition.field("type", .among(["vzdump"]))
        #expect(sentence([backups, .severity([.error])]) == "Les sauvegardes qui échouent vont à telephone")
        #expect(sentence([.severity([.warning, .error])]) == "Ce qui pose problème va à telephone")
        #expect(sentence([.field("type", .among(["package-updates", "system-mail"]))]) == "Les mises à jour et les mails du système vont à telephone")
        #expect(sentence([.severity([.info, .unknown])]) == "Ce qui est de gravité information ou non précisée va à telephone")
        #expect(sentence([backups, .field("job-id", .among(["backup-1"])), .field("hostname", .among(["aris"]))]) == "Les sauvegardes de «\u{00A0}Chaque nuit\u{00A0}» sur aris vont à telephone")
        #expect(sentence([.field("hostname", .among(["aris"])), .hours("mon..fri 8-18")]) == "Tout sur aris du lundi au vendredi de 08:00 à 18:00 va à telephone")
        #expect(sentence([backups, .severity([.error])], isAnyEnough: true) == "Les sauvegardes, ou ce qui échoue vont à telephone")
        #expect(sentence([backups, .severity([.info])], isInverted: true) == "Tout sauf les sauvegardes qui se passent bien va à telephone")
        // Proxmox does not invert a rule without conditions.
        #expect(sentence([], isInverted: true) == "Tout va à telephone")
    }

    @Test func `a rule starts with what nobody hears of`() {
        var plan = NotificationPlan()
        #expect(NotificationRuleDraft(telling: [.failedBackup], among: plan).rule.conditions == [.field("type", .among(["vzdump"])), .severity([.error])])
        // Two that share nothing but their kind.
        #expect(NotificationRuleDraft(telling: [.failedBackup, .doneBackup], among: plan).rule.conditions == [.field("type", .among(["vzdump"]))])
        #expect(!NotificationRuleDraft(telling: [.updates], among: plan).isReady)
        // To somebody who is listening.
        plan.targets = ["a1", "a2"].map { NotificationTarget($0, .gotify(server: "")) }
        plan.targets[0].isOn = false
        var draft = NotificationRuleDraft(telling: [.updates], among: plan)
        #expect(draft.isReady && draft.rule.targets == ["a2"])
        draft.rule[field: "type"] = []
        #expect(!draft.isReady)
    }
}

struct TargetDraftTests {
    private let plan = NotificationPlan()

    @Test func `going back to a channel loses nothing, and the name follows until it is chosen`() {
        var draft = TargetDraft(new: .ntfy)
        let topic = draft.form.typed["topic"]
        draft.name = "Téléphone"
        draft.channel = .discord
        #expect(draft.name == "Discord" && !draft.isReady(among: plan))
        draft.form.typed["token"] = "https://discord.com/api/webhooks/1234/aB-c"
        #expect(draft.isReady(among: plan) && draft.secrets["token"] == "1234/aB-c")
        draft.name = "Salon"
        draft.channel = .ntfy
        #expect(draft.name == "Salon" && draft.form.typed["topic"] == topic)
    }

    @Test func `an address is enough for the usual providers`() {
        var draft = TargetDraft(new: .smtp)
        for text in ["c", "camille@", "camille@gmail.com"] { draft.write(from: text) }
        draft.form.typed["password"] = "abcd"
        #expect(draft.isReady(among: plan))
        guard case .smtp(let smtp) = draft.route else { Issue.record("not a mail"); return }
        #expect(smtp.server == "smtp.gmail.com" && smtp.user == "camille@gmail.com" && smtp.mail.addresses == ["camille@gmail.com"])
        draft.write(from: "camille@example.org")
        #expect(!draft.isReady(among: plan))
        draft.editSmtp { $0.server = "smtp.example.org" }
        draft.form.recipients = "camille@example.org; paul@example.org"
        #expect(draft.isReady(among: plan) && draft.route.mail?.addresses.count == 2)
    }

    @Test func `a request written by hand is checked before it leaves`() {
        var draft = TargetDraft(new: .webhook)
        func write(_ change: (inout Webhook) -> Void) {
            guard case .webhook(var webhook) = draft.form.route else { return }
            change(&webhook)
            draft.form.route = .webhook(webhook)
        }
        write { $0.address = "https://example.org/hooks/{{ secrets.token }}" }
        #expect(!draft.isReady(among: plan))
        write { $0.secrets = ["token"] }
        #expect(!draft.isReady(among: plan))
        draft.form.typed["token"] = "s3cret"
        #expect(draft.isReady(among: plan))
        write { $0.body = "{{ shout title }}" }
        #expect(!draft.isReady(among: plan))
        write { $0.body = "{{#each fields}}{{ this }}{{/each}}" }
        #expect(draft.isReady(among: plan))
        write { $0.headers.append(.init("Mauvais nom", "")) }
        #expect(!draft.isReady(among: plan))
    }

    @Test func `a value is added where it belongs`() {
        var webhook = Webhook(headers: [.init("content-type", "application/json")], body: "{ }")
        for value in ["title", "fields.type"] { webhook.write(value) }
        #expect(webhook.body == "{\n  \"title\": \"{{ escape title }}\",\n  \"type\": \"{{ fields.type }}\"\n}")
        webhook.headers = []
        webhook.write("message")
        #expect(webhook.body.hasSuffix("}{{ message }}"))
    }

    @Test func `opened by hand, a ready-made one is the same request`() {
        var draft = TargetDraft(new: .slack)
        draft.form.typed["token"] = "https://hooks.slack.com/services/T0/B0/xyz"
        let made = draft.route
        draft.openByHand()
        #expect(draft.route == made && draft.secrets["token"] == "T0/B0/xyz" && draft.isReady(among: plan))
    }

    @Test func `a known one is only sent when something changed`() {
        var target = NotificationTarget("maison", .gotify(server: "https://gotify.example.org"))
        target.comment = "Maison"
        var draft = TargetDraft(target)
        #expect(!draft.isReady(among: plan))
        draft.form.typed["token"] = "autre"
        #expect(draft.isReady(among: plan) && draft.target(among: plan) == target)
        draft = TargetDraft(target)
        draft.name = "Chez moi"
        #expect(draft.target(among: plan).comment == "Chez moi" && draft.target(among: plan).id == "maison")
    }
}
