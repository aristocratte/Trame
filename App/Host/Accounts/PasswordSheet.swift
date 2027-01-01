import ProxmoxKit
import SwiftUI

/// Another password for somebody.
struct PasswordSheet: View {
    let desk: AccountsDesk
    let user: UserID
    @State private var password = ""

    var body: some View {
        SheetFrame(title: "Mot de passe pour \(user)", symbol: "ellipsis.rectangle", confirmation: "Changer", isReady: NewPassword(password) != nil, width: 460) {
            guard let new = NewPassword(password) else { return }
            desk.ask(from: .password(user)) { link throws(ProxmoxError) in try await link.set(new, of: user) }
        } content: {
            PasswordField(password: $password, check: .password(password))
        }
    }
}

/// Typed once, and shown on demand rather than typed twice.
struct PasswordField: View {
    @Binding var password: String
    let check: TypingCheck
    var prompt = ""
    @State private var isShown = false

    var body: some View {
        Field(title: "Mot de passe") {
            HStack(spacing: 6) {
                TextEntry(title: "Mot de passe", text: $password, prompt: prompt, isSecret: !isShown)
                IconButton(symbol: isShown ? "eye.slash" : "eye", title: isShown ? "Cacher" : "Montrer") { isShown.toggle() }
            }
            if case .unfinished(let missing) = check { Text(missing).font(.small).foregroundStyle(Theme.secondary) }
            if case .wrong(let reason) = check { Text(reason).font(.small).foregroundStyle(Theme.danger) }
        }
    }
}

nonisolated extension TypingCheck {
    static func password(_ text: String) -> TypingCheck {
        if text.isEmpty { return .empty }
        if text.count < NewPassword.lengths.lowerBound { return .unfinished("\(NewPassword.lengths.lowerBound) caractères au moins") }
        return text.count > NewPassword.lengths.upperBound ? .wrong("\(NewPassword.lengths.upperBound) caractères au plus") : .valid
    }
}
