import Foundation
import ProxmoxKit
import SwiftUI

/// Where a webhook written by hand goes.
struct WebhookAddress: View {
    let webhook: Webhook
    @Binding var draft: TargetDraft

    var body: some View {
        Field(title: "Méthode") { Segments(choices: Webhook.Method.allCases.map { Choice($0, $0.rawValue.uppercased()) }, selection: $draft.webhook(webhook).method) }
    }
}

/// The rest of it: the address, and what goes with it.
struct WebhookContent: View {
    let webhook: Webhook
    @Binding var draft: TargetDraft

    var body: some View {
        let edited = $draft.webhook(webhook)
        Field(title: "Adresse") { CheckedEntry(title: "Adresse", text: edited.address, prompt: "https://example.org/hooks/{{ secrets.token }}", check: TargetDraft.address(webhook.address)) }
        PairsField(title: "En-têtes", addition: "Ajouter un en-tête", count: webhook.headers.count) { edited.wrappedValue.headers.append(.init("", "")) } remove: { edited.wrappedValue.headers.remove(at: $0) } row: { index in
            CheckedEntry(title: "Nom", text: edited.headers[at: index, or: .init("", "")].name, prompt: "Content-Type", fault: webhook.headers[index].name.isEmpty ? nil : webhook.headers[index].nameFlaw).frame(width: 190)
            TextEntry(title: "Valeur", text: edited.headers[at: index, or: .init("", "")].value, prompt: "application/json")
        }
        Field(title: "Contenu") {
            ParagraphEntry(title: "Contenu", text: edited.body, prompt: "{{ message }}", lines: 3...12)
            FlowRow(spacing: 6) {
                ForEach(pieces, id: \.title) { piece in Button(piece.title) { edited.wrappedValue.write(piece.value) }.buttonStyle(.secondary).help("{{ \(piece.value) }}") }
            }
        }
        PairsField(title: "Secrets", addition: "Ajouter un secret", count: webhook.secrets.count) { edited.wrappedValue.secrets.append(freeSecret) } remove: { remove($0, from: edited) } row: { index in
            TextEntry(title: "Nom", text: Binding { webhook.secrets[index] } set: { rename(index, to: $0, in: edited) }, prompt: "token").frame(width: 190)
            TextEntry(title: "Valeur", text: $draft.form.typed[webhook.secrets[index]], prompt: draft.prompt(for: webhook.secrets[index], or: ""), isSecret: true)
        }
    }

    /// What a notification holds, by the names Proxmox gives it.
    private var pieces: [(title: String, value: String)] {
        [("Titre", "title"), ("Message", "message"), ("Gravité", "severity"), ("Date", "timestamp"), ("Genre", "fields.type"), ("Serveur", "fields.hostname")] + webhook.secrets.map { ("Secret \($0)", "secrets.\($0)") }
    }

    private var freeSecret: String { (["token"] + (2...20).map { "token\($0)" }).first { !webhook.secrets.contains($0) } ?? "" }

    /// What was typed for it goes along.
    private func rename(_ index: Int, to name: String, in edited: Binding<Webhook>) {
        let (old, new) = (webhook.secrets[index], name.filter { $0.isASCII && ($0.isLetter || $0.isNumber || "-_".contains($0)) })
        if old == new { return }
        let value = draft.form.typed[old]
        draft.form.typed[old] = ""
        if !webhook.secrets.contains(new) { draft.form.typed[new] = value }
        edited.wrappedValue.secrets[index] = new
    }

    private func remove(_ index: Int, from edited: Binding<Webhook>) {
        draft.form.typed[webhook.secrets[index]] = ""
        edited.wrappedValue.secrets.remove(at: index)
    }
}

nonisolated extension Webhook {
    var isJSON: Bool { headers.contains { $0.name.lowercased() == "content-type" && $0.value.contains("json") } }

    /// One more value at the end of the body: under its own name when that is an object in JSON.
    mutating func write(_ value: String) {
        let place = body.lastIndex { !$0.isWhitespace }
        guard isJSON, let place, body[place] == "}" else { return body += "{{ \(value) }}" }
        let before = body[..<place].trimmingCharacters(in: .whitespacesAndNewlines)
        let name = value.split(separator: ".").last ?? ""
        body = "\(before)\(before.hasSuffix("{") ? "" : ",")\n  \"\(name)\": \"{{ \(["title", "message"].contains(value) ? "escape \(value)" : value) }}\"\n}"
    }
}

extension Binding<TargetDraft> {
    /// The webhook of the draft, for one that is written by hand.
    fileprivate func webhook(_ shown: Webhook) -> Binding<Webhook> {
        Binding<Webhook> { if case .webhook(let webhook) = wrappedValue.form.route { webhook } else { shown } } set: { wrappedValue.form.route = .webhook($0) }
    }
}

extension Array {
    /// A row that has just been taken away is still drawn once.
    fileprivate subscript(at index: Int, or missing: Element) -> Element {
        get { indices.contains(index) ? self[index] : missing }
        set { if indices.contains(index) { self[index] = newValue } }
    }
}
