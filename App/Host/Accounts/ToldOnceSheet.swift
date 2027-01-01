import ProxmoxKit
import SwiftUI

/// Something that is told this once. There is nothing to cancel: it is done, and closing forgets it.
struct ToldOnceSheet<Content: View>: View {
    let title: String
    let symbol: String
    @ViewBuilder let content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 12) {
                IconTile(symbol: symbol, side: 34)
                Text(title).font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.ink)
            }
            content
            Button("C’est noté") { dismiss() }
                .buttonStyle(.primary)
                .keyboardShortcut(.defaultAction)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(20)
        .frame(width: 480)
        .background(Theme.block)
        .presentationBackground(Theme.block)
        // A key pressed by mistake would lose it.
        .interactiveDismissDisabled()
    }
}

struct SecretSheet: View {
    let token: APIToken
    /// Where it was to have a right, and has none.
    let lost: [String]

    var body: some View {
        ToldOnceSheet(title: "Secret du jeton \(token.id.split(separator: "!").last ?? "")", symbol: "key") {
            Field(title: "Nom complet") { CopyButton(text: token.id) }
            Field(title: "Secret, montré cette seule fois") { CopyButton(text: token.secret) }
            if !lost.isEmpty { Explanation(text: "Cet accès n’a pas pu lui être donné\u{00A0}: \(lost.joined(separator: ", "))") }
        }
    }
}

/// The codes to keep on paper.
struct RecoverySheet: View {
    let codes: [String]
    let user: UserID

    var body: some View {
        ToldOnceSheet(title: "Codes de secours pour \(user)", symbol: "list.number") {
            Field(title: "Montrés cette seule fois, chacun ne sert qu’une fois") { CopyButton(text: codes.joined(separator: "\n")) }
        }
    }
}
