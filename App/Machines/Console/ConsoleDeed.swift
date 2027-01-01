import SwiftUI

/// What a button of the console does: something at once, or a question first.
enum ConsoleDeed {
    case act(() -> Void)
    case ask(ConsoleQuestion)
}

struct ConsoleQuestion {
    let title: String
    /// What it changes, and what it takes.
    var consequence: String?
    /// The usual one comes last.
    let answers: [Answer]

    struct Answer: Identifiable {
        let title: String
        let perform: () -> Void

        var id: String { title }
    }
}

extension ConsoleQuestion {
    /// About something a machine only takes at its next start: now, or whenever that comes.
    init(title: String, consequence: String, change: @escaping (_ restartsNow: Bool) -> Void) {
        self.init(title: title, consequence: consequence, answers: [
            Answer(title: "Au prochain démarrage") { change(false) }, Answer(title: "Redémarrer maintenant") { change(true) },
        ])
    }
}

struct DeedButton<Label: View>: View {
    let deed: ConsoleDeed
    @ViewBuilder let label: Label
    @State private var isAsking = false

    var body: some View {
        switch deed {
        case .act(let act):
            Button(action: act) { label }
        case .ask(let question):
            Button { isAsking = true } label: { label }
                .popover(isPresented: $isAsking, arrowEdge: .bottom) { QuestionView(question: question) }
        }
    }
}

/// Return answers nothing here: it may have been meant for the machine.
private struct QuestionView: View {
    let question: ConsoleQuestion
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(question.title)
                    .font(.blockTitle)
                    .foregroundStyle(Theme.ink)
                if let consequence = question.consequence {
                    Text(consequence)
                        .font(.text)
                        .foregroundStyle(Theme.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button("Annuler") { dismiss() }
                    .buttonStyle(.secondary)
                    .keyboardShortcut(.cancelAction)
                ForEach(question.answers) { answer in
                    Button(answer.title) {
                        dismiss()
                        answer.perform()
                    }
                    .buttonStyle(ActionButtonStyle(kind: answer.id == question.answers.last?.id ? .primary : .secondary))
                }
            }
        }
        .lineLimit(nil)
        .multilineTextAlignment(.leading)
        .padding(18)
        .frame(maxWidth: 480, alignment: .leading)
        // As dark as what it comes out of, whatever the theme.
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(.dark)
    }
}
