import SwiftUI

/// Takes a server off the list, with what the app had left on this Mac and on the server.
struct ForgetSheet: View {
    let server: SavedServer
    let library: ServerLibrary
    @State private var stage = Stage.asking
    @Environment(\.dismiss) private var dismiss

    private enum Stage: Hashable {
        case asking
        case working
        /// The Keychain would not let go of the secret.
        case refused(String)
        /// It is off the list, and its token is still on the server. Why.
        case left(String)
    }

    var body: some View {
        StepFrame(title: title, symbol: isLeft ? "key" : "minus.circle", tint: isLeft ? Theme.warning : nil, close: stage == .working ? nil : { dismiss() }) {
            switch stage {
            case .asking, .working:
                VStack(spacing: 8) {
                    Fate(
                        symbol: "key", tint: Theme.danger, title: server.token.id,
                        detail: server.token.isOwn ? "Supprimé du trousseau et du serveur" : "Effacé du trousseau, gardé sur le serveur"
                    )
                    Fate(symbol: "shippingbox", tint: Theme.good, title: "Ses machines", detail: "Inchangées")
                }
                if stage == .working { WorkStrokes(share: nil) }
            case .refused(let reason):
                Explanation(text: reason)
            case .left(let reason):
                VStack(alignment: .leading, spacing: 14) {
                    Explanation(text: reason)
                    Field(title: "À supprimer dans Proxmox\u{00A0}: Centre de données, Permissions, Jetons d’API") {
                        HStack {
                            CopyButton(text: server.token.id)
                            Spacer(minLength: 0)
                        }
                        .padding(12)
                        .background(Theme.page, in: .rect(cornerRadius: Radius.tile))
                    }
                }
            }
        } buttons: {
            Spacer()
            if isLeft {
                Button("Compris") { dismiss() }
                    .buttonStyle(.primary)
                    .keyboardShortcut(.defaultAction)
            } else {
                Button("Annuler") { dismiss() }
                    .buttonStyle(.secondary)
                    .disabled(stage == .working)
                Button(isRefused ? "Oublier quand même" : "Oublier") { Task { await forget(leavingSecret: isRefused) } }
                    .buttonStyle(.danger)
                    .keyboardShortcut(.defaultAction)
                    .disabled(stage == .working)
            }
        }
        .animation(Motion.layout, value: stage)
    }

    private var title: String { isLeft ? "Son jeton est resté sur le serveur" : "Oublier \(server.name)" }
    private var isLeft: Bool { if case .left = stage { true } else { false } }
    private var isRefused: Bool { if case .refused = stage { true } else { false } }

    private func forget(leavingSecret: Bool) async {
        stage = .working
        do {
            switch try await library.forget(server, leavingSecret: leavingSecret) {
            case .deleted, .notOurs: dismiss()
            case .left(let reason): stage = .left(reason)
            }
        } catch { stage = .refused(error.explanation) }
    }
}

/// What becomes of something.
private struct Fate: View {
    let symbol: String
    let tint: Color
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 12) {
            IconTile(symbol: symbol, tint: tint)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.label).foregroundStyle(Theme.ink)
                Text(detail).font(.small).monospacedDigit().foregroundStyle(Theme.secondary).truncationMode(.middle)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(8)
        .background(Theme.control, in: .rect(cornerRadius: Radius.tile))
    }
}
