import SwiftUI

/// What can be said of a text while it is being typed.
nonisolated enum TypingCheck: Hashable, Sendable {
    case empty
    /// Right so far. Says what is missing.
    case unfinished(String)
    /// Typing more will not make it right. Says why.
    case wrong(String)
    case valid

    /// - Parameter flaw: why it cannot be sent, `nil` when it can.
    init(flaw: String?) { self = flaw.map(TypingCheck.wrong) ?? .valid }

    /// Whether it can be sent. Empty only means that nothing was asked for.
    var isAcceptable: Bool { self == .valid || self == .empty }

    /// Proxmox separates the fields of an option with commas, names them with equals signs, and has no way to write either inside.
    static func path(_ text: String, startingWith root: String = "/") -> TypingCheck {
        if text.isEmpty { return .empty }
        if !text.hasPrefix(root) { return root.hasPrefix(text) ? .unfinished("Un chemin complet, qui commence par \(root)") : .wrong("Un chemin complet commence par \(root)") }
        if text == root { return .unfinished("Il manque la suite du chemin") }
        if text.contains(where: { ",=".contains($0) }) { return .wrong("Proxmox n’accepte ici ni virgule ni signe égal") }
        if text.split(separator: "/").contains(where: { $0 == "." || $0 == ".." }) { return .wrong("Le chemin ne peut pas contenir de « . » ni de « .. »") }
        return .valid
    }
}

/// A field that says what is wrong with what it holds, once the typing stops: nobody likes to be told off in the middle of a word.
struct CheckedEntry: View {
    let title: String
    @Binding var text: String
    var prompt = ""
    let check: TypingCheck
    var isSecret = false
    @State private var hasWaited = false

    init(title: String, text: Binding<String>, prompt: String = "", check: TypingCheck, isSecret: Bool = false) {
        self.title = title
        _text = text
        self.prompt = prompt
        self.check = check
        self.isSecret = isSecret
    }

    /// - Parameter fault: `nil` when nothing is wrong.
    init(title: String, text: Binding<String>, prompt: String = "", fault: String?) {
        self.init(title: title, text: text, prompt: prompt, check: TypingCheck(flaw: fault))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextEntry(title: title, text: $text, prompt: prompt, isSecret: isSecret, isRefused: isWrong)
            if let remark {
                Text(remark)
                    .font(.small)
                    .foregroundStyle(isWrong ? Theme.danger : Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity)
            }
        }
        .animation(Motion.state, value: remark)
        .task(id: text) {
            hasWaited = false
            if (try? await Task.sleep(for: .seconds(0.7))) != nil { hasWaited = true }
        }
    }

    private var isWrong: Bool {
        if hasWaited, case .wrong = check { true } else { false }
    }

    private var remark: String? {
        guard hasWaited else { return nil }
        return switch check {
        case .empty, .valid: nil
        case .unfinished(let missing): missing
        case .wrong(let reason): reason
        }
    }
}
