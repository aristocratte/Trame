import SwiftUI

/// The second factor. The sixth digit sends it.
struct CodeQuestion: View {
    @Bindable var flow: ConnectionFlow

    var body: some View {
        VStack(spacing: 14) {
            CodeEntry(code: $flow.code, isRefused: flow.progress.failure != nil && flow.code.isEmpty)
                .disabled(flow.isWorking)
            if let failure = flow.progress.failure { Explanation(text: failure).fixedSize() }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .onChange(of: flow.code) { flow.proceed() }
    }
}

/// The server has let the app in, and the Keychain did not take what it takes to come back.
struct KeepingView: View {
    let token: String
    let reason: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                IconTile(symbol: "key", tint: Theme.warning)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Le jeton de ce Mac n’est pas encore gardé").font(.label).foregroundStyle(Theme.ink)
                    Text(token).font(.small).foregroundStyle(Theme.secondary).truncationMode(.middle)
                }
                .lineLimit(1)
            }
            if let reason { Explanation(text: reason) }
        }
    }
}
