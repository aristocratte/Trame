import ProxmoxKit
import SwiftUI

/// Asks before a machine is shut down, and on what terms for whoever wants others than usual.
struct ShutdownQuestion: View {
    let question: String
    /// How long Proxmox waits unless it is told, in seconds.
    let usualDelay: Int
    let confirm: (ShutdownTerms) -> Void

    @State private var terms = ShutdownTerms()
    @State private var holdsRefusedEntry = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(question).font(.blockTitle).foregroundStyle(Theme.ink)
            AdvancedFold {
                VStack(spacing: 0) {
                    AnswerRow(title: "Attendre au plus", symbol: "timer") {
                        NumberEntry(title: "Attendre au plus", value: $terms.delay, unit: "s", range: 1...86_400, prompt: "\(usualDelay)\u{00A0}s").frame(width: 92)
                    }
                    AnswerRow(title: "Puis forcer l’arrêt", symbol: MachineCommand.stop.symbol, tint: terms.cutsPower ? Theme.danger : nil) {
                        Switch(title: "Puis forcer l’arrêt", isOn: $terms.cutsPower)
                    }
                    .help("Comme si on coupait le courant\u{00A0}: ce qui n’est pas encore écrit sur ses disques est perdu. Sinon elle reste allumée.")
                }
            }
            HStack(spacing: 8) {
                Button("Annuler") { dismiss() }
                    .buttonStyle(.secondary)
                    .keyboardShortcut(.cancelAction)
                Button(MachineCommand.shutdown.title) {
                    dismiss()
                    confirm(terms)
                }
                .buttonStyle(.danger)
                .keyboardShortcut(.defaultAction)
                .disabled(holdsRefusedEntry)
            }
        }
        .onPreferenceChange(RefusedEntry.self) { holdsRefusedEntry = $0 }
        .padding(18)
        .frame(width: 330, alignment: .leading)
    }
}

nonisolated extension ShutdownTerms {
    /// Nothing is said of those that are the usual ones.
    var job: MachineJob { self == ShutdownTerms() ? .power(.shutdown) : .shutDown(self) }
}
