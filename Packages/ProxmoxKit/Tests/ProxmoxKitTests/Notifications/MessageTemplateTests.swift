import Foundation
import Testing
@testable import ProxmoxKit

struct MessageTemplateTests {
    private static let values = JSONValue.object([
        "title": .string("Échec d’une sauvegarde"), "message": .string("a \"b\"\n/c"), "severity": .string("error"), "timestamp": .integer(1_798_000_000),
        "fields": .object(["hello": .string("hello world"), "test": .string("escaped\nstring")]), "secrets": .object(["topic": .string("x")]),
    ])

    private func filled(_ text: String) throws(MessageTemplate.Flaw) -> String { try MessageTemplate(text).filled(with: Self.values) }

    @Test(arguments: [
        ("{{ fields.test }}", "escaped\nstring"), ("{{ escape fields.test }}", "escaped\\nstring"), ("{{ json fields }}", #"{"hello":"hello world","test":"escaped\nstring"}"#),
        ("{{ json fields.hello }}", #""hello world""#), ("{{ url-encode fields.hello }}", "hello%20world"), ("{{ json severity }}", #""error""#), ("{{{ severity }}}", "error"),
        ("{{escape message}}", #"a \"b\"\n/c"#), ("{{ url-encode title }}", "%C3%89chec%20d%E2%80%99une%20sauvegarde"), ("{{ timestamp }}", "1798000000"),
        (#"{{#if (eq severity "error")}}high{{else}}default{{/if}}"#, "high"), (#"{{#unless (eq severity 'error')}}a{{else}}b{{/unless}}"#, "b"), ("{{#if fields.none}}a{{/if}}", ""),
        (#"{"a": "{{! rien }}{{ secrets.topic }}"}"#, #"{"a": "x"}"#), (#"\{{ title }}"#, "{{ title }}"), ("{ rien }}", "{ rien }}"),
    ])
    func `it fills in what Proxmox does`(text: String, expected: String) throws { #expect(try filled(text) == expected) }

    @Test(arguments: [
        ("{{ mesage }}", MessageTemplate.Flaw.unknownValue("mesage")), ("{{ secrets.token }}", .unknownValue("secrets.token")), ("{{ escape fields.none }}", .unknownValue("fields.none")),
        ("{{ shout title }}", .unknownHelper("shout")), ("{{ title", .unclosed("{{ title")), ("{{#if title}}a", .unclosed("{{#if")), ("a{{/if}}", .unclosed("{{/if}}")),
        ("{{#each fields}}a{{/each}}", .elaborate("#each fields")), ("{{ len title }}", .elaborate("len")),
    ])
    func `it says what would not leave`(text: String, flaw: MessageTemplate.Flaw) { #expect(throws: flaw) { try filled(text) } }
}

struct WebhookRecipeTests {
    private static let services: [WebhookRecipe.Service] = [.ntfy(server: "https://ntfy.example.com", hasToken: false), .ntfy(server: "", hasToken: true), .discord, .slack, .telegram]

    @Test func `each writes a webhook it knows again, and none knows one written by hand`() {
        for recipe in Self.services.flatMap({ [WebhookRecipe($0), WebhookRecipe($0, hasDetails: false)] }) {
            #expect(WebhookRecipe(recipe.webhook) == recipe)
            var changed = recipe.webhook
            changed.body += " "
            #expect(WebhookRecipe(changed) == nil)
        }
    }

    @Test func `what leaves can be read by the service, whatever the log holds`() throws {
        let example = NotificationExample(title: "Échec \"web\"", message: "a\nb \"c\"", severity: .error, date: .now, fields: [:])
        for service in Self.services {
            for hasDetails in [true, false] {
                let sent = try WebhookRecipe(service, hasDetails: hasDetails).webhook.filled(for: example)
                #expect(!sent.address.contains("{{") && !sent.body.contains("{{"))
                if sent.headers.contains(.init("Content-Type", "application/json")) {
                    let read = try #require(try JSONSerialization.jsonObject(with: Data(sent.body.utf8)) as? [String: String])
                    #expect(read.values.contains { $0.contains("Échec \"web\"") })
                }
            }
        }
        let phone = try WebhookRecipe(Self.services[0]).webhook.filled(for: example)
        #expect(phone == Webhook(address: "https://ntfy.example.com/••••••", headers: [.init("Title", example.title), .init("Priority", "high")], body: example.message, secrets: ["topic"]))
        let form = try WebhookRecipe(.discord).webhook.filled(for: example).body
        #expect(form.hasPrefix("--trame-4f1c9a7e\r\nContent-Disposition: form-data; name=\"payload_json\"\r\n\r\n{\"content\": \"Échec \\\"web\\\"\"}\r\n--trame-4f1c9a7e\r\n"))
        #expect(form.hasSuffix("\r\n\r\na\nb \"c\"\r\n\r\n--trame-4f1c9a7e--\r\n"))
    }

    @Test func `the secret is taken out of the address the service gave`() {
        #expect(WebhookRecipe.Service.discord.secret(in: " https://discord.com/api/webhooks/123456/aB-c_d\n") == "123456/aB-c_d")
        #expect(WebhookRecipe.Service.discord.secret(in: "https://discord.example.com/api/webhooks/123456/abc") == nil)
        #expect(WebhookRecipe.Service.slack.secret(in: "https://hooks.slack.com/services/T000/B000/xyz") == "T000/B000/xyz")
        #expect(WebhookRecipe.Service.slack.secret(in: "https://hooks.slack.com/services/T000") == nil)
    }
}
