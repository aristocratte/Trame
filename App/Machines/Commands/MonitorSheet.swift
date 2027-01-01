import ProxmoxKit
import SwiftUI

/// Talks to QEMU, which runs the machine, for whoever knows its commands.
struct MonitorSheet: View {
    let session: ServerSession
    let machine: Machine
    let done: () -> Void

    @State private var transcript = MonitorTranscript()
    @State private var command = ""
    @State private var isAsking = false
    @FocusState private var isTyping: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                IconTile(symbol: MachineCommand.openMonitor.symbol, side: 34)
                Text("Moniteur \(machine.name.withDe)")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                IconButton(symbol: "xmark", title: "Fermer", isFilled: false) {
                    dismiss()
                    done()
                }
                .keyboardShortcut(.cancelAction)
            }
            answers
                .frame(height: 380)
                .background(Theme.page, in: .rect(cornerRadius: Radius.tile))
            HStack(spacing: 8) {
                TextEntry(title: "Commande", text: $command, prompt: "Commande")
                    .focused($isTyping)
                    .onSubmit(submit)
                    .onKeyPress(.upArrow) { recall(-1) }
                    .onKeyPress(.downArrow) { recall(1) }
                Button("Envoyer", action: submit)
                    .buttonStyle(.primary)
                    .disabled(typed.isEmpty)
            }
            .popover(isPresented: $isAsking, arrowEdge: .top) { question }
        }
        .padding(20)
        .frame(width: 720)
        .background(Theme.block)
        .presentationBackground(Theme.block)
        .task { isTyping = true }
    }

    private var answers: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                ForEach(transcript.exchanges) { exchange in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(exchange.command).foregroundStyle(Theme.accent)
                        switch exchange.answer {
                        case .pending: ProgressView().controlSize(.mini)
                        case .ready(let answer): if !answer.isEmpty { Text(answer).foregroundStyle(Theme.ink) }
                        case .failed(let reason): Text(reason).foregroundStyle(Theme.danger)
                        }
                    }
                }
            }
            .font(.code)
            .lineSpacing(4)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
        }
        .defaultScrollAnchor(.bottom, for: .sizeChanges)
        .overlay {
            if transcript.exchanges.isEmpty {
                HStack(spacing: 8) {
                    ForEach(MonitorTranscript.usual, id: \.self) { usual in
                        Button(usual) { send(usual) }.buttonStyle(.secondary)
                    }
                }
            }
        }
    }

    /// In the words of the command of the app that does the same.
    @ViewBuilder private var question: some View {
        if let cut = MonitorTranscript.cut(by: typed), case .launch(_, let question?) = cut.course(for: machine) {
            Confirmation(question: question.text, consequence: question.consequence, confirmation: cut.title) { send(typed) }
        }
    }

    private var typed: String { command.trimmingCharacters(in: .whitespaces) }

    private func submit() {
        if typed.isEmpty { return }
        if MonitorTranscript.cut(by: typed) != nil { isAsking = true } else { send(typed) }
    }

    private func send(_ text: String) {
        command = ""
        isTyping = true
        let exchange = transcript.ask(text)
        Task {
            do throws(ProxmoxError) {
                transcript.answer(exchange, with: .ready(try await session.link.parts.machines.monitor(text, of: machine)))
            } catch {
                transcript.answer(exchange, with: .failed(error.explanation))
            }
            // It may have paused the machine, or turned it off.
            await session.refresh()
        }
    }

    private func recall(_ step: Int) -> KeyPress.Result {
        guard let earlier = transcript.recall(step) else { return .ignored }
        command = earlier
        return .handled
    }
}
