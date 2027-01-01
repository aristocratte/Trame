import Foundation
import ProxmoxKit
import SwiftUI

/// What a ready-made webhook makes of a backup that failed, as the phone shows it.
struct MessageBubble: View {
    let recipe: WebhookRecipe
    let channel: Channel
    let host: String

    var body: some View {
        let example = NotificationExample.failedBackup(of: "web", on: host, at: .now)
        HStack(alignment: .top, spacing: 12) {
            IconTile(symbol: channel.symbol, tint: Theme.accent)
            VStack(alignment: .leading, spacing: 3) {
                Text(example.title).font(.label).foregroundStyle(Theme.ink)
                if recipe.hasDetails {
                    Text(isInFile ? "proxmox.txt" : example.message).font(.code).foregroundStyle(Theme.secondary).lineLimit(3)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(Theme.page, in: .rect(cornerRadius: Radius.tile))
        .accessibilityElement(children: .combine)
    }

    private var isInFile: Bool { recipe.service == .discord || recipe.service == .telegram }
}

/// What a webhook written by hand would send, or what keeps it from leaving.
struct WebhookPreview: View {
    let webhook: Webhook
    let host: String

    var body: some View {
        switch Result(catching: { () throws(MessageTemplate.Flaw) in try webhook.filled(for: .failedBackup(of: "web", on: host, at: .now)) }) {
        case .success(let sent):
            FileText(text: sent.asRequest)
            if sent.isJSON, (try? JSONSerialization.jsonObject(with: Data(sent.body.utf8), options: .fragmentsAllowed)) == nil { Explanation(text: "Ce contenu n’est pas du JSON\u{00A0}: il manque sans doute une virgule ou un guillemet") }
        case .failure(let flaw): Explanation(text: flaw.words)
        }
    }
}

nonisolated extension Webhook {
    /// `POST https://…`, its headers, and its body.
    fileprivate var asRequest: String { (["\(method.rawValue.uppercased()) \(address)"] + headers.map { "\($0.name): \($0.value)" } + (body.isEmpty ? [] : ["", body])).joined(separator: "\n") }
}
