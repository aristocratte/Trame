import ProxmoxKit
import SwiftUI

/// Asks for the password of root when Proxmox would not take a token. What was refused then goes through by itself.
struct RootSheet: View {
    let gate: RootGate
    let question: RootGate.Question
    let server: String

    @State private var password = Secret()
    @State private var code = ""
    @State private var confirm: RootAnswer.Code?
    @State private var isWorking = false
    @State private var failure: String?
    @FocusState private var isTyping: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                IconTile(symbol: "lock", tint: Theme.accent, side: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(confirm == nil ? "Mot de passe de root" : "Code de root")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    Text("Proxmox réserve cette action à root sur \(server)")
                        .font(.text)
                        .foregroundStyle(Theme.secondary)
                        .help(question.refusal)
                }
            }
            if confirm == nil {
                TextEntry(title: "Mot de passe", text: $password.text, isSecret: true, isRefused: failure != nil && password.isEmpty)
                    .focused($isTyping)
                    .onSubmit(send)
                    .disabled(isWorking)
            } else {
                CodeEntry(code: $code, isRefused: failure != nil && code.isEmpty)
                    .disabled(isWorking)
                    .frame(maxWidth: .infinity)
            }
            if let failure { Explanation(text: failure) }
            HStack(spacing: 8) {
                Spacer()
                Button("Annuler") { gate.giveUp() }
                    .buttonStyle(.secondary)
                    .keyboardShortcut(.cancelAction)
                Button("Continuer", action: send)
                    .buttonStyle(.primary)
                    .keyboardShortcut(.defaultAction)
                    .disabled(isWorking || (confirm == nil ? password.isEmpty : code.count < ConnectionFlow.codeLength))
            }
        }
        .padding(20)
        .frame(width: 420)
        .background(Theme.block)
        .presentationBackground(Theme.block)
        .onAppear { isTyping = true }
        // The sixth digit sends it.
        .onChange(of: code) { if code.count == ConnectionFlow.codeLength { send() } }
        .interactiveDismissDisabled()
    }

    private func send() {
        guard !isWorking else { return }
        (isWorking, failure) = (true, nil)
        Task {
            do throws(ProxmoxError) {
                if let confirm { gate.admit(try await confirm(code)) } else { confirm = try await gate.open(with: password.text) }
            } catch {
                failure = error == .signInRefused ? (confirm == nil ? "Mot de passe refusé." : "Code refusé.") : error.explanation
                code = ""
            }
            password.forget()
            isWorking = false
            isTyping = true
        }
    }
}

extension View {
    /// On the window: whatever page has asked for something Proxmox keeps for root.
    func asksForRoot(_ gate: RootGate, of server: String) -> some View {
        sheet(item: Binding { gate.question } set: { if $0 == nil { gate.giveUp() } }) { RootSheet(gate: gate, question: $0, server: server) }
    }
}
