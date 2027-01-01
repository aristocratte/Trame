import ProxmoxKit
import SwiftUI

/// What a service gives, that has to be typed once.
struct RecipeFields: View {
    @Binding var draft: TargetDraft
    let recipe: WebhookRecipe

    var body: some View {
        switch recipe.service {
        case .ntfy:
            // In plain sight: it is typed again on the phone.
            Field(title: "Sujet, à suivre dans l’app ntfy") {
                CheckedEntry(title: "Sujet", text: $draft.form.typed["topic"], prompt: draft.prompt(for: "topic", or: "proxmox-x7k2m9pq"), check: draft.secretCheck("topic", of: recipe))
            }
        case .discord: field("token", "Adresse du webhook", "https://discord.com/api/webhooks/…").help("Dans Discord\u{00A0}: Modifier le salon, Intégrations, Webhooks")
        case .slack: field("token", "Adresse du webhook", "https://hooks.slack.com/services/…").help("Dans Slack\u{00A0}: une app avec « Incoming Webhooks »")
        case .telegram:
            field("token", "Jeton du bot", "123456789:AAF…").help("Donné par @BotFather")
            field("chat", "Conversation", "123456789").help("Votre numéro, donné par @userinfobot, ou celui d’un groupe")
        }
    }

    private func field(_ name: String, _ title: String, _ example: String) -> some View {
        Field(title: title) { CheckedEntry(title: title, text: $draft.form.typed[name], prompt: draft.prompt(for: name, or: example), check: draft.secretCheck(name, of: recipe), isSecret: true) }
    }
}

struct RecipeOptions: View {
    @Binding var draft: TargetDraft
    let recipe: WebhookRecipe

    var body: some View {
        if case .ntfy(let server, let hasToken) = recipe.service {
            FieldGrid {
                Field(title: "Serveur ntfy") {
                    CheckedEntry(title: "Serveur ntfy", text: Binding { server } set: { draft.recipe?.service = .ntfy(server: $0, hasToken: hasToken) }, prompt: "https://ntfy.sh", check: draft.serverCheck)
                }
                Field(title: "Jeton d’accès") {
                    CheckedEntry(title: "Jeton d’accès", text: Binding { draft.form.typed["token"] } set: { typeToken($0, server) }, prompt: hasToken ? draft.prompt(for: "token", or: "") : "Aucun", check: draft.secretCheck("token", of: recipe), isSecret: true)
                }
            }
        }
        AnswerRow(title: "Avec le détail de ce qui s’est passé", symbol: "text.alignleft") {
            Switch(title: "Avec le détail", isOn: Binding { recipe.hasDetails } set: { isOn in withAnimation(Motion.state) { draft.recipe?.hasDetails = isOn } })
        }
        AnswerRow(title: "Écrire la requête soi-même", symbol: "curlybraces") {
            Button("Ouvrir") { withAnimation(Motion.layout) { draft.openByHand() } }.buttonStyle(.secondary)
        }
    }

    /// The header that carries it is only there when there is one.
    private func typeToken(_ token: String, _ server: String) {
        draft.form.typed["token"] = token
        draft.recipe?.service = .ntfy(server: server, hasToken: !token.isEmpty || draft.isKept("token"))
    }
}

struct GotifyFields: View {
    @Binding var draft: TargetDraft

    var body: some View {
        if case .gotify(let server) = draft.form.route {
            Field(title: "Serveur Gotify") { CheckedEntry(title: "Serveur Gotify", text: Binding { server } set: { draft.form.route = .gotify(server: $0) }, prompt: "https://gotify.example.org", check: TargetDraft.address(server)) }
            Field(title: "Jeton de l’application") {
                CheckedEntry(title: "Jeton de l’application", text: $draft.form.typed[NotificationSecrets.token], prompt: draft.prompt(for: NotificationSecrets.token, or: "AbCdEf123456789"), check: .valid, isSecret: true)
            }
            .help("Dans Gotify\u{00A0}: Apps, Create Application")
        }
    }
}
