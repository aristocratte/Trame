import ProxmoxKit
import SwiftUI

/// In place of the pages of a server that has not answered since the app was opened. It is asked again every few seconds: its pages come by themselves.
struct SilentServerPage: View {
    let session: ServerSession
    /// `nil` as long as it may still answer.
    let failure: ProxmoxError?
    let library: ServerLibrary
    @State private var isHeldBack = false
    /// Most answer before anybody has had time to wonder.
    @State private var isLate = false

    var body: some View {
        let saved = library[session.id]?.saved
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(
                title: session.name, state: failure == nil ? ("Connexion…", Theme.secondary) : ServerStanding(session).remark,
                facts: saved.map { [$0.address.displayName, String($0.token.user)] } ?? []
            ) {
                IconTile(symbol: "server.rack", tint: failure == nil ? nil : Theme.danger, side: 42)
            } commands: {
                EmptyView()
            }
            Block(title: "Connexion") {
                LinePicture(state: isHeldBack ? .held : failure == nil ? .trying : .broken, caption: saved?.address.displayName ?? "")
                if let failure { Explanation(text: failure.explanation) }
                if isHeldBack {
                    LocalNetworkNotice()
                } else if case .unreachable = failure, let saved {
                    NoAnswerNotice(address: saved.address)
                }
            } actions: {
                if let saved { Button("Se reconnecter…") { library.signInAgain(to: saved) }.buttonStyle(.secondary) }
            }
            .frame(maxWidth: 640)
            .padding(.horizontal, Spacing.page)
            .padding(.top, 14)
        }
        .opacity(failure != nil || isHeldBack || isLate ? 1 : 0)
        .task {
            try? await Task.sleep(for: .milliseconds(700))
            withAnimation(Motion.state) { isLate = true }
        }
        .task {
            guard let address = saved?.address else { return }
            _ = await library.door.waitForLocalNetwork(to: address) { isHeldBack = true }
            isHeldBack = false
        }
    }
}
