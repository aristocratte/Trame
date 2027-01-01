import AppKit
import ProxmoxKit

/// What would be lost if the app went now. What the server has started, it finishes without us.
nonisolated struct Departure: Equatable {
    let losses: [String]

    init(losses: [String]) { self.losses = losses }

    /// - Parameter hosts: where updates are being installed. They only go on as long as their terminal does.
    @MainActor init(from sessions: [ServerSession], leaving files: MachineFiles, installing hosts: [Node.ID] = []) {
        losses = hosts.map { "Les mises à jour de \($0) s’arrêteront au milieu, si elles ne sont pas finies." } + sessions.flatMap { session in
            session.uploads.all.filter { $0.failure == nil }.map { "\($0.name) n’arrivera pas sur le serveur." }
                // Its system goes on coming, and nobody asks for the machine afterwards.
                + session.workshop.makings.filter(\.isOnlyPlanned).map { "\($0.machine.name) ne sera pas créée." }
                + (session.snapshot?.machines ?? []).filter { !files.file(of: $0.id, on: session.id).edited.isEmpty }.map { "Les réglages modifiés \($0.name.withDe) ne sont pas appliqués." }
        }
    }

    /// Asks only when something would be lost.
    @MainActor func isAllowed() -> Bool {
        guard !losses.isEmpty else { return true }
        let alert = NSAlert()
        alert.messageText = "Quitter Trame maintenant\u{00A0}?"
        alert.informativeText = losses.prefix(6).joined(separator: "\n")
        alert.addButton(withTitle: "Rester")
        alert.addButton(withTitle: "Quitter").hasDestructiveAction = true
        return alert.runModal() == .alertSecondButtonReturn
    }
}
