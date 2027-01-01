import Foundation

/// A webhook for a service people have on their phone, written for them.
public struct WebhookRecipe: Hashable, Sendable {
    public var service: Service
    /// All that Proxmox has to say, and not the title alone.
    public var hasDetails = true

    public enum Service: Hashable, Sendable {
        /// `https://ntfy.sh` or a server of one's own, with a token when it guards its topics.
        case ntfy(server: String, hasToken: Bool)
        case discord, slack, telegram
    }

    public init(_ service: Service, hasDetails: Bool = true) { (self.service, self.hasDetails) = (service, hasDetails) }

    /// The one that writes this very webhook. `nil` when somebody wrote it by hand.
    public init?(_ webhook: Webhook) {
        let server = webhook.address.components(separatedBy: Self.topic)[0]
        let services: [Service] = [.ntfy(server: server, hasToken: false), .ntfy(server: server, hasToken: true), .discord, .slack, .telegram]
        guard let recipe = services.flatMap({ [WebhookRecipe($0), WebhookRecipe($0, hasDetails: false)] }).first(where: { $0.webhook == webhook }) else { return nil }
        self = recipe
    }

    private static let topic = "/{{ secrets.topic }}"

    public var webhook: Webhook {
        let title = "{{ escape title }}"
        switch service {
        case .ntfy(let server, let hasToken):
            // Apart from the message: ntfy makes a file of one that is long, and only the title is read then. Proxmox sends no accent in a header, and only the mails of the system have some.
            let headers: [Webhook.Header] = (hasDetails ? [.init("Title", "{{ title }}")] : [])
                + [.init("Priority", #"{{#if (eq severity "error")}}high{{else}}default{{/if}}"#)] + (hasToken ? [.init("Authorization", "Bearer {{ secrets.token }}")] : [])
            return Webhook(address: server + Self.topic, headers: headers, body: hasDetails ? "{{ message }}" : "{{ title }}", secrets: hasToken ? ["token", "topic"] : ["topic"])
        case .discord:
            let address = "https://discord.com/api/webhooks/{{ secrets.token }}", text = #"{"content": "\#(title)"}"#
            return hasDetails ? Self.form(address, ["payload_json": text], file: "files[0]") : Self.json(address, text)
        case .slack:
            return Self.json("https://hooks.slack.com/services/{{ secrets.token }}", hasDetails ? #"{"text": "*\#(title)*\n```{{ escape message }}```"}"# : #"{"text": "\#(title)"}"#)
        case .telegram:
            let address = "https://api.telegram.org/bot{{ secrets.token }}/"
            var webhook = hasDetails ? Self.form(address + "sendDocument", ["caption": "{{ title }}", "chat_id": "{{ secrets.chat }}"], file: "document")
                : Self.json(address + "sendMessage", #"{"chat_id": "{{ secrets.chat }}", "text": "\#(title)"}"#)
            webhook.secrets = ["chat", "token"]
            return webhook
        }
    }

    private static func json(_ address: String, _ body: String) -> Webhook {
        Webhook(address: address, headers: [.init("Content-Type", "application/json")], body: body, secrets: ["token"])
    }

    /// With the message in a file: Discord and Telegram refuse one that is longer than a few thousand letters, and the log of a backup is.
    private static func form(_ address: String, _ fields: [String: String], file: String) -> Webhook {
        let edge = "trame-4f1c9a7e"
        let parts = fields.sorted { $0.key < $1.key }.map { "Content-Disposition: form-data; name=\"\($0.key)\"\r\n\r\n\($0.value)" }
            + ["Content-Disposition: form-data; name=\"\(file)\"; filename=\"proxmox.txt\"\r\nContent-Type: text/plain; charset=utf-8\r\n\r\n{{ message }}\r\n"]
        return Webhook(
            address: address, headers: [.init("Content-Type", "multipart/form-data; boundary=\(edge)")], body: parts.map { "--\(edge)\r\n\($0)\r\n" }.joined() + "--\(edge)--\r\n", secrets: ["token"]
        )
    }
}

extension WebhookRecipe.Service {
    /// What a service gives is a whole address, and the end of it is the secret. `nil` when it is not one of its addresses.
    public func secret(in pasted: String) -> String? {
        let pasted = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
        let match = switch self {
        case .discord: pasted.wholeMatch(of: /https:\/\/(?:[a-z]+\.)?discord(?:app)?\.com\/api\/(?:v[0-9]+\/)?webhooks\/([0-9]+\/[A-Za-z0-9_-]+)/)
        case .slack: pasted.wholeMatch(of: /https:\/\/hooks\.slack\.com\/services\/([A-Za-z0-9]+\/[A-Za-z0-9]+\/[A-Za-z0-9]+)/)
        case .ntfy, .telegram: nil as Regex<(Substring, Substring)>.Match?
        }
        return match.map { String($0.1) }
    }
}
