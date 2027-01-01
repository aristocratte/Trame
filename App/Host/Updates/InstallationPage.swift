import ProxmoxKit
import SwiftUI

/// The terminal where Proxmox installs the updates, and asks what has to be asked. It goes on when the page is left.
struct InstallationPage: View {
    let host: Host
    let desk: UpdatesDesk
    let shell: HostShell

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HostHeader(section: .updates, host: host, state: shell.isOver ? ("Installation terminée", Theme.good) : ("Installation", Theme.accent), facts: facts) {
                if shell.call?.stage == .live {
                    ConfirmButton(question: "Fermer le terminal\u{00A0}?", consequence: "Si l’installation n’est pas finie, elle s’arrête au milieu et le serveur peut rester bancal. Elle est finie quand le terminal attend une commande.", confirmation: "Fermer") { leave() } label: { Text("Fermer") }
                        .buttonStyle(.secondary)
                } else {
                    Button("Revenir aux mises à jour", action: leave).buttonStyle(.secondary)
                }
            }
            HostTerminal(session: host.session, shell: shell)
                .padding(.horizontal, Spacing.page)
                .padding(.top, 10)
                .padding(.bottom, 8)
        }
    }

    /// The way most people reach a server at home is updated with the rest.
    private var facts: [String] {
        let cutsTheLine = desk.news.families.contains { $0.packages.contains { $0.name == "tailscale" } }
        return cutsTheLine && !shell.isOver ? ["Le terminal se fige quelques secondes quand Tailscale redémarre"] : []
    }

    private func leave() { withAnimation(Motion.layout) { desk.leaveInstallation() } }
}
