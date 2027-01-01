import Foundation

/// Reads what people type and gives it back the way Proxmox wants it, or `nil` when it would refuse it.
nonisolated enum TypedText {
    /// `home-lab`, `web.lan`.
    static func hostName(_ text: String) -> String? {
        text.split(separator: ".", omittingEmptySubsequences: false).allSatisfy(isLabel) ? text : nil
    }

    /// `lan example.org`, however they are separated.
    static func domains(_ text: String) -> String? { list(text) { hostName($0) != nil } }

    /// `1.1.1.1 2606:4700:4700::1111`, however they are separated.
    static func addresses(_ text: String) -> String? { list(text, of: isAddress) }

    /// Also `fe80::1%eth0`: one that only means something on one card.
    private static func isAddress(_ text: String) -> Bool {
        IPVersion.four.check(host: text) == .valid || IPVersion.six.check(host: String(text.prefix { $0 != "%" })) == .valid && !text.hasSuffix("%")
    }

    /// `2026-12-28`, or `2026-12-28 8:30`, which is written `2026-12-28T08:30:00`.
    static func moment(_ text: String) -> String? {
        guard let match = text.wholeMatch(of: /(\d{4})-(\d{1,2})-(\d{1,2})(?:[T ](\d{1,2}):(\d{2})(?::(\d{2}))?)?/) else { return nil }
        let day = [match.1, match.2, match.3].compactMap { Int($0) }
        let time = [match.4, match.5, match.6].map { $0.flatMap { Int($0) } ?? 0 }
        let parts = DateComponents(year: day[0], month: day[1], day: day[2], hour: time[0], minute: time[1], second: time[2])
        guard parts.isValidDate(in: Calendar(identifier: .gregorian)) else { return nil }
        let date = String(format: "%04d-%02d-%02d", day[0], day[1], day[2])
        return match.4 == nil ? date : date + String(format: "T%02d:%02d:%02d", time[0], time[1], time[2])
    }

    static func uuid(_ text: String) -> String? { UUID(uuidString: text)?.uuidString.lowercased() }

    private static func isLabel(_ text: Substring) -> Bool {
        !text.isEmpty && text.first != "-" && text.last != "-" && text.allSatisfy { $0 == "-" || $0.isASCII && ($0.isLetter || $0.isNumber) }
    }

    private static func list(_ text: String, of isRight: (String) -> Bool) -> String? {
        let words = text.split { " ,;".contains($0) }.map(String.init)
        return !words.isEmpty && words.allSatisfy(isRight) ? words.joined(separator: " ") : nil
    }
}
