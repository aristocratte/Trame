import Testing
@testable import ProxmoxKit

struct NotificationTargetTests {
    /// As the server of today answers, with a webhook beside.
    static func server(_ more: [String: [StubServer.Reply]] = [:]) throws -> StubServer {
        try StubServer([
            "GET /cluster/notifications/endpoints": [.data(#"[{"name":"gotify"},{"name":"sendmail"},{"name":"smtp"},{"name":"webhook"},{"name":"pigeon"}]"#)],
            "GET /cluster/notifications/endpoints/sendmail": [.data(#"[{"comment":"Send mails to root@pam's email address","mailto-user":["root@pam"],"name":"mail-to-root","origin":"builtin"}]"#)],
            "GET /cluster/notifications/endpoints/smtp": [.data(#"[{"name":"poste","server":"smtp.example.com","mode":"starttls","username":"moi","from-address":"moi@example.com","mailto":["moi@example.com"],"disable":true,"origin":"user-created"}]"#)],
            "GET /cluster/notifications/endpoints/gotify": [.data(#"[{"name":"gotify","server":"https://gotify.example.com","origin":"user-created"}]"#)],
            "GET /cluster/notifications/endpoints/webhook": [.data(#"[{"name":"telephone","comment":"Téléphone","url":"https://ntfy.example.com/{{ secrets.topic }}","method":"post","header":["name=Markdown,value=WWVz"],"body":"e3sgbWVzc2FnZSB9fQ==","secret":["name=topic"],"origin":"user-created"}]"#)],
            "GET /cluster/notifications/matchers": [.data(#"[{"comment":"Route all notifications to mail-to-root","mode":"all","name":"default-matcher","origin":"builtin","target":["mail-to-root"]}]"#)],
            "GET /cluster/notifications/matcher-field-values": [.data(#"[{"field":"type","value":"vzdump"},{"field":"hostname","value":"aris"},{"field":"job-id","value":"backup-1","comment":"Chaque nuit"}]"#)],
        ].merging(more) { $1 })
    }

    @Test func `the four ways are read, Proxmox's own last`() async throws {
        let plan = try await Self.server().client.notificationPlan()
        #expect(plan.kinds == Set(NotificationTarget.Kind.allCases))
        #expect(plan.targets.map(\.id) == ["gotify", "poste", "telephone", "mail-to-root"])
        #expect(plan.targets.map(\.isOn) == [true, false, true, true] && plan.targets.last?.origin == .builtIn)
        guard case .webhook(let webhook) = plan.targets[2].route, case .smtp(let smtp) = plan.targets[1].route else { Issue.record("not the right ways"); return }
        #expect(webhook == Webhook(address: "https://ntfy.example.com/{{ secrets.topic }}", headers: [.init("Markdown", "Yes")], body: "{{ message }}", secrets: ["topic"]))
        #expect(smtp.encryption == .startTLS && smtp.port == nil && smtp.mail.addresses == ["moi@example.com"])
        #expect(plan.values.last == .init(field: "job-id", text: "backup-1", comment: "Chaque nuit"))
    }

    @Test func `a webhook leaves with its secrets, and only its secrets say what they hold`() async throws {
        let server = try StubServer("POST /cluster/notifications/endpoints/webhook", .data("null"))
        var secrets = NotificationSecrets()
        secrets["topic"] = "maison-x7k2"
        try await server.client.add(NotificationTarget("telephone", .webhook(Webhook(address: "https://ntfy.example.com/{{ secrets.topic }}", body: "é", secrets: ["topic"]))), secrets: secrets)
        #expect(server.requests.first?.body == "body=w6k%3D&method=post&secret=name%3Dtopic%2Cvalue%3DbWFpc29uLXg3azI%3D&url=https%3A%2F%2Fntfy.example.com%2F%7B%7B%20secrets.topic%20%7D%7D&name=telephone")
        #expect("\(secrets)" == "topic")
    }

    @Test func `only what changed is sent, and a secret that was not typed stays`() async throws {
        let path = "/cluster/notifications/endpoints"
        let server = try Self.server(["PUT \(path)/webhook/telephone": [.data("null")], "PUT \(path)/smtp/poste": [.data("null")]])
        let targets = try await server.client.notificationPlan().targets
        guard case .webhook(var webhook) = targets[2].route, case .smtp(var smtp) = targets[1].route else { Issue.record("not the right ways"); return }
        // Another secret beside the first, which is kept by its name alone.
        webhook.secrets.append("token")
        var (phone, secrets) = (targets[2], NotificationSecrets())
        (phone.route, phone.comment, secrets["token"]) = (.webhook(webhook), "", "s3cret")
        try await server.client.change(targets[2], to: phone, secrets: secrets)
        #expect(server.requests.last?.body == "secret=name%3Dtopic&secret=name%3Dtoken%2Cvalue%3DczNjcmV0&delete=comment")
        // Without an account, its password goes too.
        (smtp.user, smtp.port) = ("", 2525)
        var mail = targets[1]
        (mail.route, mail.isOn) = (.smtp(smtp), true)
        try await server.client.change(targets[1], to: mail, secrets: NotificationSecrets())
        #expect(server.requests.last?.body == "port=2525&delete=disable&delete=password&delete=username")
        let sent = server.requests.count
        try await server.client.change(targets[0], to: targets[0], secrets: NotificationSecrets())
        #expect(server.requests.count == sent)
    }

    @Test func `a trial that does not leave says why`() async throws {
        let server = try StubServer("POST /cluster/notifications/targets/telephone/test", .refusal(status: 500, message: "Could not test target: https://ntfy.example.com/<masked>: status code 403"))
        await #expect(throws: ProxmoxError.rejected("Could not test target: https://ntfy.example.com/<masked>: status code 403")) { try await server.client.test("telephone") }
    }
}
