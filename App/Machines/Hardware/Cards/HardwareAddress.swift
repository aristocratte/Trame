/// `BC:24:11:6D:21:59`, however it is typed.
nonisolated enum HardwareAddress {
    static func check(_ text: String) -> TypingCheck {
        if text.isEmpty { return .empty }
        let example = "Douze caractères, comme BC:24:11:6D:21:59"
        guard text.allSatisfy({ $0.isASCIIHexDigit || separators.contains($0) }) else { return .wrong("Des chiffres et des lettres de A à F") }
        let digits = digits(of: text)
        if digits.count > 12 { return .wrong(example) }
        // Otherwise it stands for a group of cards, and Proxmox turns it down.
        if digits.count > 1, let second = digits[1].hexDigitValue, !second.isMultiple(of: 2) {
            return .wrong("Le deuxième caractère doit être 0, 2, 4, 6, 8, A, C ou E")
        }
        return digits.count == 12 ? .valid : .unfinished(example)
    }

    /// As Proxmox writes it. What is not an address stays as it is.
    static func tidy(_ text: String) -> String {
        guard check(text) == .valid else { return text }
        let digits = digits(of: text)
        return stride(from: 0, to: 12, by: 2).map { String(digits[$0..<$0 + 2]) }.joined(separator: ":")
    }

    private static let separators: Set<Character> = [":", "-", ".", " "]

    private static func digits(of text: String) -> [Character] {
        text.uppercased().filter { !separators.contains($0) }.map(\.self)
    }
}
