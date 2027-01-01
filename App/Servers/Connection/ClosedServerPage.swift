import ProxmoxKit
import SwiftUI

/// In place of the pages of a server that is closed: why it is, and what opens it again.
struct ClosedServerPage: View {
    let server: KnownServer
    let library: ServerLibrary
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(
                title: server.saved.name, state: server.closure.map { ($0.title, $0.color) },
                facts: [server.saved.address.displayName, String(server.saved.token.user)]
            ) {
                IconTile(symbol: "server.rack", tint: server.closure?.color, side: 42)
            } commands: {
                EmptyView()
            }
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.block) {
                    if let closure = server.closure { answer(to: closure) }
                    if let failure { Explanation(text: failure) }
                }
                .padding(.horizontal, Spacing.page)
                .padding(.top, 14)
                .padding(.bottom, Spacing.page)
            }
            .scrollIndicators(.never)
        }
    }

    @ViewBuilder private func answer(to closure: KnownServer.Closure) -> some View {
        switch closure {
        case .secretGone:
            notice("key.slash", "Le secret de son jeton n’est plus dans le trousseau") { signIn }
        case .tokenRefused:
            notice("person.crop.circle.badge.xmark", "Ce serveur ne reconnaît plus le jeton de ce Mac") {
                Button("Réessayer") { Task { await library.open(server.id) } }.buttonStyle(.secondary)
                signIn
            }
        case .withheld(let refusal):
            notice("lock", refusal.explanation) {
                Button("Réessayer") { Task { await library.open(server.id) } }.buttonStyle(.primary)
            }
        case .certificate(let question):
            ChangedCertificateBlock(question: question, address: server.saved.address.displayName) {
                Button("Réessayer") { Task { await library.open(server.id) } }.buttonStyle(.secondary)
                Button("Accepter le nouveau") { Task { await accept(question.certificate) } }.buttonStyle(.danger)
            }
        }
    }

    private var signIn: some View {
        Button("Se reconnecter") { library.signInAgain(to: server.saved) }.buttonStyle(.primary)
    }

    private func notice(_ symbol: String, _ text: String, @ViewBuilder buttons: () -> some View) -> some View {
        EmptyLine(symbol: symbol, text: text) { HStack(spacing: 8, content: buttons) }
            .padding(Spacing.inset)
            .background(Theme.block, in: .rect(cornerRadius: Radius.block))
    }

    private func accept(_ certificate: PresentedCertificate) async {
        do { try await library.trust(certificate, of: server.id) } catch { failure = error.explanation }
    }
}

/// Everything has stopped: somebody has to compare before anything goes on.
private struct ChangedCertificateBlock<Buttons: View>: View {
    let question: CertificateQuestion
    let address: String
    @ViewBuilder let buttons: Buttons

    var body: some View {
        Block(title: question.title) {
            LinePicture(state: .blocked, caption: address)
            CertificateView(question: question)
        } actions: {
            buttons
        }
        .frame(maxWidth: 640)
    }
}

extension KnownServer.Closure {
    /// In a word, next to the name.
    var title: String {
        switch self {
        case .secretGone, .tokenRefused: "À reconnecter"
        case .withheld: "Trousseau fermé"
        case .certificate: "Certificat différent"
        }
    }

    var color: Color {
        if case .certificate = self { Theme.danger } else { Theme.warning }
    }
}
