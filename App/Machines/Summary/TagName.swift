/// What Proxmox takes as a tag: letters, digits, `_`, `-`, `+` and `.`, the first being none of the last three.
nonisolated enum TagName {
    static func isValid(_ name: String) -> Bool {
        name.wholeMatch(of: /[A-Za-z0-9_][A-Za-z0-9_\-+.]*/) != nil
    }

    /// Of what has been typed or pasted: `web, prod`.
    static func check(_ text: String) -> TypingCheck {
        let names = names(in: text)
        if names.isEmpty { return .empty }
        guard let wrong = names.first(where: { !isValid($0) }) else { return .valid }
        let startsWrong = isValid(String(wrong.drop { "-+.".contains($0) }))
        return .wrong(startsWrong ? "Une étiquette commence par une lettre ou un chiffre" : "Pas d’accent, ni de signe autre que _\u{00A0}-\u{00A0}+\u{00A0}.")
    }

    /// All of it or nothing.
    /// Proxmox does not tell `Web` from `web`: what is already there is not added twice.
    static func adding(_ text: String, to tags: [String]) -> [String]? {
        guard check(text) == .valid else { return nil }
        return names(in: text).reduce(into: tags) { tags, name in
            if !tags.contains(where: { $0.lowercased() == name.lowercased() }) { tags.append(name) }
        }
    }

    private static func names(in text: String) -> [String] {
        text.split { $0 == "," || $0 == ";" || $0.isWhitespace }.map(String.init)
    }
}
