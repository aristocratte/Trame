import ProxmoxKit
import SwiftUI

/// A rule as people would say it: « Accepter SSH depuis 192.168.1.0/24 ».
nonisolated struct RuleSentence: Equatable {
    struct Part: Equatable {
        let text: String
        /// What the eye looks for, as opposed to the words that hold it together.
        let isKey: Bool
    }

    private(set) var parts: [Part] = []

    init(_ rule: FirewallRule) {
        guard let verdict = rule.verdict else {
            say("Appliquer le groupe", then: rule.action)
            return
        }
        parts = [Part(text: "\(verdict.verb) \(rule.subject)", isKey: true)]
        if rule.direction != .outgoing || rule.source != nil || rule.sourcePort != nil {
            let port = rule.sourcePort.map { " (port \(PortText.spoken($0)))" } ?? ""
            say("depuis", then: (rule.source.map(AddressText.spoken) ?? "partout") + port)
        }
        if rule.direction != .incoming || rule.destination != nil { say("vers", then: rule.destination.map(AddressText.spoken) ?? "partout") }
    }

    var text: String { parts.map(\.text).joined(separator: " ") }

    private mutating func say(_ link: String, then key: String) {
        parts += [Part(text: link, isKey: false), Part(text: key, isKey: true)]
    }
}

nonisolated extension FirewallRule {
    /// What it is about: `SSH`, `TCP 8080`, or everything.
    var subject: String {
        if let macro { return Service.named(macro).spoken }
        guard let transport else { return "tout" }
        // Older rules have the kind of message where others have their ports.
        if let message = icmpType ?? (PortText.areUsed(by: transport) ? nil : destinationPort) {
            let version = transport == "icmp" ? "" : " IPv6"
            return switch message {
            case "echo-request": "le ping\(version)"
            case "echo-reply": "la réponse au ping\(version)"
            case "any": "tout \(transport.uppercased())"
            default: "\(transport.uppercased()) \(message)"
            }
        }
        return destinationPort.map { "\(transport.uppercased()) \(PortText.spoken($0))" } ?? "tout \(transport.uppercased())"
    }

    /// What the sentence leaves out.
    var facts: [String] {
        [macro.map { Service.named($0).ports }, card, log.map { _ in "Noté au journal" }, comment].compactMap(\.self).filter { !$0.isEmpty }
    }
}

/// The sentence on one line, its words lighter than what they hold together.
struct RuleSentenceText: View {
    let rule: FirewallRule

    var body: some View {
        let sentence = RuleSentence(rule)
        Text(sentence.parts.enumerated().reduce(into: AttributedString()) { text, part in
            var piece = AttributedString(part.offset == 0 ? part.element.text : " \(part.element.text)")
            piece.font = part.element.isKey ? .label : .text
            piece.foregroundColor = rule.isOn && part.element.isKey ? Theme.ink : Theme.secondary
            text += piece
        })
        .monospacedDigit()
        .accessibilityLabel(sentence.text)
    }
}
