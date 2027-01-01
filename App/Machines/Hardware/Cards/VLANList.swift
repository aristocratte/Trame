import ProxmoxKit

/// The VLANs a card lets through: `10;20;100-110`.
nonisolated enum VLANList {
    static let numbers = 1...4094

    /// Only a virtual machine takes ranges.
    static func check(_ text: String, in kind: Machine.Kind) -> TypingCheck {
        if text.isEmpty { return .empty }
        let example = kind == .container ? "Des numéros séparés par des points-virgules" : "Des numéros ou des plages, comme 10;20;100-110"
        guard text.allSatisfy({ $0.isASCIIDigit || " ,;-".contains($0) }) else { return .wrong(example) }
        if kind == .container, text.contains("-") { return .wrong("Un conteneur ne prend pas de plage") }
        for part in parts(of: text) {
            let ends = part.split(separator: "-", omittingEmptySubsequences: false)
            if ends.count > 2 || ends.first == "" { return .wrong(example) }
            if ends.last == "" { return .unfinished(example) }
            let values = ends.compactMap { Int($0) }
            if values.contains(where: { !numbers.contains($0) }) { return .wrong("De \(numbers.lowerBound) à \(numbers.upperBound)") }
            if values.count == 2, values[0] >= values[1] { return .wrong("La plage \(part) est à l’envers") }
        }
        return .valid
    }

    /// As Proxmox writes it, whatever stands between the numbers.
    static func tidy(_ text: String) -> String {
        parts(of: text).joined(separator: ";")
    }

    private static func parts(of text: String) -> [Substring] {
        text.split { " ,;".contains($0) }
    }
}
