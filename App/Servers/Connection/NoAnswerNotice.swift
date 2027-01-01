import AppKit
import ProxmoxKit
import SwiftUI

/// What to check when nobody answers at an address.
struct NoAnswerNotice: View {
    let address: ServerAddress

    var body: some View {
        switch Whereabouts(of: address) {
        case .local:
            Advice(
                symbol: "wifi", title: "Ce Mac est-il sur le même réseau\u{00A0}?", detail: "Ailleurs, il faut un VPN ou Tailscale", opensLocalNetwork: true
            )
        case .tailscale:
            Advice(symbol: "point.3.connected.trianglepath.dotted", title: "Tailscale est-il allumé\u{00A0}?", detail: "Sur ce Mac et sur le serveur")
        case .elsewhere: EmptyView()
        }
    }
}

/// macOS is asking the person, or was told no. What waits for it goes on by itself once the answer is yes.
struct LocalNetworkNotice: View {
    var body: some View {
        Advice(
            symbol: "hand.raised", title: "Autorisez l’accès au réseau local", detail: "Confidentialité et sécurité, Réseau local", opensLocalNetwork: true
        )
    }
}

private struct Advice: View {
    let symbol: String
    let title: String
    let detail: String
    /// Whether macOS may be what stands in the way.
    var opensLocalNetwork = false

    var body: some View {
        HStack(spacing: 12) {
            IconTile(symbol: symbol, tint: Theme.warning)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.label).foregroundStyle(Theme.ink)
                Text(detail).font(.small).foregroundStyle(Theme.secondary)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            if opensLocalNetwork, let settings = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_LocalNetwork") {
                Button("Réglages") { NSWorkspace.shared.open(settings) }
                    .buttonStyle(.secondary)
                    .help("Vérifier que macOS laisse Trame joindre le réseau local")
            }
        }
        .padding(10)
        .background(Theme.page, in: .rect(cornerRadius: Radius.tile))
    }
}
