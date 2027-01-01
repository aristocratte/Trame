import ProxmoxKit
import SwiftUI

/// The way into a server: the form, and what may have to be answered after it. The same on the first page of the app and in a sheet.
struct ConnectionPanel: View {
    @Bindable var flow: ConnectionFlow
    /// `nil` on the first page: there is nothing behind it to go back to.
    let close: (() -> Void)?
    /// Goes to the server that has just been connected, or to the one that was there already.
    let open: (ServerSession.ID) -> Void
    @FocusState private var focus: ConnectionFlow.Entry?

    var body: some View {
        Group {
            if let close {
                StepFrame(title: title, symbol: symbol, tint: tint, close: close) {
                    LinePicture(state: line, caption: caption)
                    question.transition(.opacity)
                } buttons: {
                    ForEach(answers.filter { $0.weight == .quiet }) { answer in
                        // Its words start where everything else does.
                        AnswerButton(answer: answer).buttonStyle(.quiet).padding(.leading, -12)
                    }
                    Spacer()
                    ForEach(answers.filter { $0.weight != .quiet }) { answer in
                        AnswerButton(answer: answer).buttonStyle(ActionButtonStyle(kind: answer.weight == .primary ? .primary : .secondary))
                    }
                }
            } else {
                page
            }
        }
        .animation(Motion.layout, value: flow.progress)
        // Return goes to the next field that needs something, and sends the form when none does.
        .onSubmit(send)
        .onChange(of: flow.step.isOver) {
            if case .connected(let server) = flow.step { open(server) }
        }
        .onDisappear { flow.abandon() }
        .task(id: Asked(isForm: flow.step.isForm, way: flow.way)) {
            // The sheet has to make room for it first.
            try? await Task.sleep(for: .milliseconds(100))
            if flow.step.isForm { focus = flow.progress.entry ?? flow.missing ?? .address }
        }
        .onChange(of: flow.progress) {
            if let entry = flow.progress.entry { focus = entry }
        }
    }

    /// What the focus starts again from.
    private struct Asked: Equatable {
        let isForm: Bool
        let way: ConnectionFlow.Way
    }

    private func send() {
        if flow.step.isForm, let entry = flow.missing { focus = entry } else { flow.proceed() }
    }

    @ViewBuilder private var question: some View {
        switch flow.step {
        case .form: ConnectionForm(flow: flow, focus: $focus)
        case .certificate(let question, _): CertificateView(question: question)
        case .code: CodeQuestion(flow: flow)
        case .keeping(let arrival): KeepingView(token: arrival.server.token.id, reason: flow.progress.failure)
        case .connected: Color.clear.frame(height: 1)
        }
    }

    /// The picture has the top of the card, and what there is to press is as wide as what it sends.
    private var page: some View {
        VStack(spacing: 0) {
            LinePicture(state: line, caption: caption, isLarge: true).padding(4)
            VStack(alignment: .leading, spacing: 20) {
                Text(title)
                    .font(.pageTitle)
                    .foregroundStyle(Theme.ink)
                    .contentTransition(.opacity)
                question.transition(.opacity)
                HStack(spacing: 8) {
                    ForEach(answers) { AnswerButton(answer: $0).buttonStyle(WideButtonStyle(isPrimary: $0.weight == .primary)) }
                }
            }
            .padding([.horizontal, .bottom], 24)
            .padding(.top, 20)
        }
        .frame(width: 460)
        .background(Theme.block, in: .rect(cornerRadius: Radius.block))
    }

    /// What can be answered to the question on show, the expected answer last.
    private var answers: [Answer] {
        let goBack = Answer("Retour", .quiet, isEnabled: flow.canGoBack) { withAnimation(Motion.layout) { flow.goBack() } }
        let cancel = close.map { [Answer("Annuler", .secondary, action: $0)] } ?? []
        switch (flow.step, flow.progress) {
        case (.form, .known(let server, let elsewhere)):
            let another = Answer("C’est un autre serveur", .quiet) { withAnimation(Motion.layout) { flow.goOnAnyway() } }
            return (elsewhere == nil ? [] : [another]) + cancel + [Answer("Ouvrir \(server.name)", .primary, isExpected: true) { open(server.id) }]
        case (.form, _):
            // On its page there is nothing to close: what can be stopped is the attempt.
            if close == nil, flow.isWorking { return [Answer("Annuler", .secondary) { flow.giveUp() }] }
            return cancel + [Answer("Se connecter", .primary, isExpected: true, isEnabled: !flow.isWorking, action: send)]
        case (.certificate(let question, _), _) where question.reason == .unknown:
            // The Return key does not accept a certificate: it has just been pressed for the form.
            return [goBack] + cancel + [Answer("Faire confiance", .primary, action: trust)]
        case (.certificate, _):
            return (close == nil ? [] : [goBack])
                + [Answer("Accepter le nouveau", .secondary, action: trust), Answer("Ne pas se connecter", .primary, isExpected: true, action: close ?? flow.goBack)]
        case (.code, _):
            return [goBack] + cancel + [Answer("Valider", .primary, isExpected: true, isEnabled: flow.isReady && !flow.isWorking, action: send)]
        case (.keeping, _):
            return [goBack] + cancel + [Answer("Réessayer", .primary, isExpected: true, isEnabled: !flow.isWorking, action: send)]
        case (.connected, _): return []
        }
    }

    private func trust() { withAnimation(Motion.layout) { flow.trustCertificate() } }

    // The same frame for every question: only what they say changes.

    private var title: String {
        switch flow.step {
        case .form: flow.renewed.map { "Se reconnecter à \($0.name)" } ?? (close == nil ? "Connexion à Proxmox" : "Connecter un serveur")
        case .certificate(let question, _): question.title
        case .code: "Code à six chiffres"
        case .keeping: "Garder l’accès"
        case .connected: "Connecté"
        }
    }

    private var symbol: String {
        switch flow.step {
        case .form, .connected: "server.rack"
        case .certificate(let question, _): question.symbol
        case .code: "ellipsis.rectangle"
        case .keeping: "key"
        }
    }

    private var tint: Color? {
        if case .certificate(let question, _) = flow.step { question.tint } else { nil }
    }

    private var line: LinePicture.State {
        switch flow.progress {
        case .working: return .trying
        case .heldBack: return .held
        case .silent, .stranger: return .broken
        default: break
        }
        return switch flow.step {
        case .form: flow.recognised == nil ? .resting : .open
        case .certificate(let question, _): question.reason == .unknown ? .unsure : .blocked
        case .code, .keeping, .connected: .open
        }
    }

    /// Who is at the other end, once it has shown itself.
    private var caption: String {
        switch flow.step {
        case .form: flow.recognised.map { names($0.certificateName, $0.place.address) } ?? ""
        case .certificate(_, let found): names(found.certificate.commonName, found.address)
        case .code(let doorstep, _): names(doorstep.certificateName, doorstep.place.address)
        case .keeping(let arrival): arrival.server.address.displayName
        case .connected: ""
        }
    }

    /// The name in the certificate and the address are often the same.
    private func names(_ certificate: String?, _ address: ServerAddress) -> String {
        [certificate.flatMap { $0 == address.host ? nil : $0 }, address.displayName].compactMap(\.self).joined(separator: "   ")
    }
}

/// Something to press under a question.
private struct Answer: Identifiable {
    /// Plain words, for what leads elsewhere. The one thing to do is primary.
    enum Weight { case quiet, secondary, primary }

    let title: String
    let weight: Weight
    /// The Return key presses it.
    let isExpected: Bool
    let isEnabled: Bool
    let action: () -> Void

    init(_ title: String, _ weight: Weight, isExpected: Bool = false, isEnabled: Bool = true, action: @escaping () -> Void) {
        (self.title, self.weight, self.isExpected, self.isEnabled, self.action) = (title, weight, isExpected, isEnabled, action)
    }

    var id: String { title }
}

private struct AnswerButton: View {
    let answer: Answer

    var body: some View {
        Button(answer.title, action: answer.action)
            .keyboardShortcut(answer.isExpected ? .defaultAction : nil)
            .disabled(!answer.isEnabled)
    }
}

/// For a second server, or to sign in to one again.
struct ConnectionSheet: View {
    let flow: ConnectionFlow
    let open: (ServerSession.ID) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ConnectionPanel(flow: flow, close: { dismiss() }) { server in
            dismiss()
            open(server)
        }
    }
}

extension ConnectionFlow.Step {
    fileprivate var isForm: Bool { if case .form = self { true } else { false } }
    fileprivate var isOver: Bool { if case .connected = self { true } else { false } }
}

extension ConnectionFlow.Progress {
    /// What the questions after the form have to say.
    var failure: String? {
        if case .failed(let reason) = self { reason } else { nil }
    }
}
