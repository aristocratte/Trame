import ProxmoxKit
import SwiftUI

/// Asked before a door is shut. The better answer is often to leave one open.
struct ClosingSheet: View {
    let closing: FirewallDesk.Closing
    /// « Plus rien n’entrera dans home-lab »
    let title: String
    let consequence: String
    /// « Tout fermer »
    let confirmation: String
    /// « Laisser entrer SSH »
    let rescue: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Text(consequence)
                    .font(.text)
                    .foregroundStyle(Theme.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button("Annuler") { dismiss() }
                    .buttonStyle(.secondary)
                    .keyboardShortcut(.cancelAction)
                Spacer(minLength: 24)
                Button(confirmation) {
                    dismiss()
                    closing.proceed()
                }
                .buttonStyle(closing.letIn == nil ? .danger : .secondary)
                if let letIn = closing.letIn {
                    Button(rescue) {
                        dismiss()
                        letIn()
                    }
                    .buttonStyle(.primary)
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(20)
        .frame(width: 480, alignment: .leading)
        .background(Theme.block)
        .presentationBackground(Theme.block)
    }
}

extension Service {
    /// How people get into a machine from afar.
    static func door(to system: String) -> Service {
        named(["win", "w2k", "wxp", "wvista"].contains(where: system.hasPrefix) ? "RDP" : "SSH")
    }
}
