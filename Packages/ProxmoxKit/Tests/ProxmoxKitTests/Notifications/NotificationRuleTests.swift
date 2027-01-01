import Testing
@testable import ProxmoxKit

struct NotificationRuleTests {
    private func rule(_ conditions: NotificationRule.Condition..., to target: String = "telephone") -> NotificationRule {
        var rule = NotificationRule("regle")
        (rule.conditions, rule.targets) = (conditions, [target])
        return rule
    }

    private func plan(_ rules: NotificationRule...) -> NotificationPlan {
        var plan = NotificationPlan()
        (plan.targets, plan.rules) = ([NotificationTarget("telephone", .webhook(Webhook()))], rules)
        return plan
    }

    @Test func `conditions are read and written as Proxmox does`() async throws {
        let entry = #"{"name":"nuit","match-severity":["error,warning"],"match-field":["exact:type=vzdump, replication","regex:job-id=^backup-=1"],"match-calendar":["mon..fri 8-12"],"mode":"any","invert-match":true,"disable":true,"target":["telephone"]}"#
        let server = try StubServer(["PUT /cluster/notifications/matchers/nuit": [.data("null")]])
        let rule = try NotificationRule(Payload(data: entry))
        #expect(rule.conditions == [.severity([.error, .warning]), .field("type", .among(["vzdump", "replication"])), .field("job-id", .pattern("^backup-=1")), .hours("mon..fri 8-12")])
        #expect(rule.isAnyEnough && rule.isInverted && !rule.isOn)
        var new = rule
        (new.conditions, new.isInverted, new.isOn) = ([.severity([.error]), .field("type", .among(["vzdump"]))], false, true)
        try await server.client.change(rule, to: new)
        #expect(server.requests.last?.body == "match-field=exact%3Atype%3Dvzdump&match-severity=error&delete=disable&delete=invert-match&delete=match-calendar")
    }

    @Test(arguments: [("8-12", "08:00-12:00"), ("mon..fri 8:00-18:30", "mon..fri 08:00-18:30"), ("Sat,sun 0:00-23:59", "sat,sun 00:00-23:59")])
    func `hours are read however they are written`(text: String, written: String) { #expect(NotificationHours(text)?.text == written) }

    @Test(arguments: ["18-8", "8", "lundi 8-12", "8-25"]) func `hours that make no sense are not`(text: String) { #expect(NotificationHours(text) == nil) }

    @Test func `who hears of an event is decided as Proxmox does`() {
        let failures = plan(rule(.field("type", .among(["vzdump"])), .severity([.error])))
        #expect(NotificationEvent.allCases.filter { failures.audience(of: $0, on: ["aris"]) == .always } == [.failedBackup])
        // Without a condition, being inverted changes nothing.
        var all = rule()
        all.isInverted = true
        #expect(plan(all).audience(of: .updates, on: ["aris"]) == .always)
        var either = rule(.field("type", .pattern("^vz")), .severity([.error]))
        either.isAnyEnough = true
        #expect(NotificationEvent.allCases.filter { plan(either).audience(of: $0, on: ["aris"]) == .nobody } == [.updates, .systemMail])
        either.isInverted = true
        #expect(plan(either).audience(of: .updates, on: ["aris"]) == .always)
    }

    @Test func `an hour, a host or a job that is left out is told`() {
        let day = rule(.hours("8-18"))
        #expect(plan(day).audience(of: .failedBackup, on: ["aris"]) == .sometimes)
        var night = day
        night.isInverted = true
        #expect(plan(day, night).audience(of: .failedBackup, on: ["aris"]) == .always)
        #expect(plan(rule(.hours("0:00-23:59"))).audience(of: .failedBackup, on: ["aris"]) == .always)
        #expect(plan(rule(.field("hostname", .among(["aris"])))).audience(of: .updates, on: ["aris", "bis"]) == .sometimes)
        #expect(plan(rule(.field("job-id", .among(["backup-1"])))).audience(of: .doneBackup, on: ["aris"]) == .nobody)
    }

    @Test func `nobody hears through a rule or a target that is off, or that is not there`() {
        var (plan, off) = (plan(rule()), rule())
        off.isOn = false
        #expect(plan.reaches("telephone"))
        plan.targets[0].isOn = false
        #expect(plan.audience(of: .failedBackup, on: ["aris"]) == .nobody)
        #expect(!self.plan(off).reaches("telephone"))
        #expect(self.plan(rule(to: "ailleurs")).audience(of: .failedBackup, on: ["aris"]) == .nobody)
    }
}
