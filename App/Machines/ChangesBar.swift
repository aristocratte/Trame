import ProxmoxKit
import SwiftUI

/// What has been changed and not sent, or what waits for a restart. It floats above the page until that is settled.
struct ChangesBar: View {
    let session: ServerSession
    let machine: Machine
    let file: MachineFile

    /// For the pages that fill the window to its bottom, and have to leave it some room.
    static func isShown(for file: MachineFile, on machine: Machine) -> Bool {
        !file.edited.isEmpty || !file.waiting.isEmpty && machine.load != nil
    }

    var body: some View {
        Group {
            if !file.edited.isEmpty {
                FloatingBar {
                    Circle().fill(Theme.accent).frame(width: 7, height: 7)
                    Text(file.edited.count == 1 ? "1 modification" : "\(file.edited.count) modifications")
                        .contentTransition(.numericText())
                    if let refusal = file.refusal {
                        Text(refusal)
                            .foregroundStyle(Theme.danger)
                            .lineLimit(2)
                            .textSelection(.enabled)
                            .frame(maxWidth: 420, alignment: .leading)
                    }
                    Color.clear.frame(width: 24, height: 1)
                    Button("Annuler") { withAnimation(Motion.layout) { file.discard() } }
                        .buttonStyle(.quiet)
                    Button("Appliquer") {
                        Task { await file.apply(to: machine, in: session) }
                    }
                    .buttonStyle(.primary)
                    .keyboardShortcut("s")
                }
                .disabled(file.isApplying)
            } else if !file.waiting.isEmpty, machine.load != nil {
                FloatingBar {
                    Image(systemName: "clock.arrow.circlepath").foregroundStyle(Theme.warning)
                    Text(file.waiting.count == 1 ? "1 réglage attend un redémarrage" : "\(file.waiting.count) réglages attendent un redémarrage")
                    Color.clear.frame(width: 24, height: 1)
                    ConfirmButton(question: "Redémarrer \(machine.name) ?", confirmation: "Redémarrer") {
                        Task { await session.launch(.power(.reboot), on: machine) }
                    } label: {
                        Text("Redémarrer")
                    }
                    .buttonStyle(.secondary)
                    .disabled(session.isWorking(on: machine))
                }
            }
        }
        .animation(Motion.layout, value: file.edited.isEmpty)
        .animation(Motion.layout, value: file.waiting.isEmpty)
    }
}
