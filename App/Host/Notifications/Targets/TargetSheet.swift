import ProxmoxKit
import SwiftUI

/// Everything about one destination. A new one only needs what its service gives.
struct TargetSheet: View {
    let desk: NotificationsDesk
    let content: NotificationsDesk.Content
    @State var draft: TargetDraft

    var body: some View {
        SheetFrame(
            title: draft.origin.map { "Modifier \($0.title)" } ?? "Nouvelle destination", symbol: draft.channel.symbol, confirmation: draft.origin == nil ? "Ajouter et essayer" : "Enregistrer",
            isReady: draft.isReady(among: content.plan), width: 720
        ) {
            desk.save(draft, among: content.plan)
        } content: {
            if draft.origin == nil {
                Field(title: "Par") {
                    ChoiceGrid {
                        ForEach(content.plan.channels, id: \.self) { channel in
                            ChoiceCard(title: channel.title, isSelected: draft.channel == channel) { withAnimation(Motion.layout) { draft.channel = channel } } picture: {
                                Image(systemName: channel.symbol).font(.system(size: 26)).foregroundStyle(draft.channel == channel ? Theme.accent : Theme.secondary)
                            }
                            .help(channel.help)
                        }
                    }
                }
            }
            FieldGrid {
                Field(title: "Nom") { CheckedEntry(title: "Nom", text: $draft.name, prompt: draft.channel.usualName, check: draft.nameCheck(among: content.plan)) }
                switch draft.form.route {
                case .mail: MailRecipients(draft: $draft, accounts: content.accounts)
                case .smtp: SmtpFields(draft: $draft)
                case .gotify: GotifyFields(draft: $draft)
                case .webhook(let webhook): if let recipe = draft.recipe { RecipeFields(draft: $draft, recipe: recipe) } else { WebhookAddress(webhook: webhook, draft: $draft) }
                }
            }
            if case .webhook(let webhook) = draft.form.route, draft.recipe == nil { WebhookContent(webhook: webhook, draft: $draft) }
            if draft.origin == nil {
                Field(title: "Y envoyer") { Segments(choices: TargetDraft.Start.allCases.map { Choice($0, $0.title) }, selection: $draft.start) }
            }
            if case .webhook(let webhook) = draft.form.route {
                if let recipe = draft.recipe { Field(title: "Ce qui arrivera") { MessageBubble(recipe: recipe, channel: draft.channel, host: host) } } else {
                    Field(title: "Ce qui partira pour une sauvegarde ratée") { WebhookPreview(webhook: webhook, host: host) }
                }
            }
            if hasOptions {
                AdvancedFold {
                    if let recipe = draft.recipe { RecipeOptions(draft: $draft, recipe: recipe) } else { MailOptions(draft: $draft, accounts: content.accounts) }
                }
            }
        }
    }

    /// Where the example comes from.
    private var host: String { content.plan.values.first { $0.field == "hostname" }?.text ?? "pve" }

    private var hasOptions: Bool { draft.recipe != nil || draft.form.route.mail != nil }
}

nonisolated extension TargetDraft.Start {
    fileprivate var title: String {
        switch self {
        case .failedBackups: "Les sauvegardes ratées"
        case .failures: "Tout ce qui échoue"
        case .everything: "Tout"
        case .nothing: "Rien"
        }
    }
}

nonisolated extension TargetDraft {
    /// In a field for a secret the server may already have.
    func prompt(for secret: String, or example: String) -> String { isKept(secret) ? "Inchangé" : example }
}
