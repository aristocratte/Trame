import Foundation

/// The name of a new machine, however people write it: a space becomes a dash, and an accent goes.
nonisolated enum MachineName {
    /// The system of a container cannot start with a longer one.
    private static let longest = 63

    /// What Proxmox will be given. `nil` when it would refuse it.
    static func read(_ typed: String) -> String? {
        let name = tidy(typed)
        return name.count <= longest ? TypedText.hostName(name) : nil
    }

    static func check(_ typed: String) -> TypingCheck {
        let name = tidy(typed)
        if name.isEmpty { return .empty }
        if read(typed) != nil { return .valid }
        if name.contains(where: { !$0.isASCII || !($0.isLetter || $0.isNumber || "-.".contains($0)) }) { return .wrong("Des lettres, des chiffres et des tirets") }
        if name.count > longest { return .wrong("\(longest) caractères au plus") }
        // On the way to `web-2`.
        if let last = name.last, "-.".contains(last), TypedText.hostName(String(name.dropLast())) != nil { return .unfinished("Une lettre ou un chiffre doit suivre") }
        return .wrong("Une lettre ou un chiffre au début et à la fin")
    }

    private static func tidy(_ typed: String) -> String {
        typed.folding(options: .diacriticInsensitive, locale: .french).split { $0 == "_" || $0.isWhitespace }.joined(separator: "-")
    }
}
