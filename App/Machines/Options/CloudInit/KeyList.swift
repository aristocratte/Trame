import SwiftUI

/// Who may enter a machine without a password.
struct KeyList: View {
    let entry: OptionEntry
    /// One a line.
    @Binding var keys: String
    @State private var isAdding: Bool
    @State private var typed = ""
    @FocusState private var isTyping: Bool

    /// - Parameter startsAdding: when there is nothing else to come for.
    init(entry: OptionEntry, keys: Binding<String>, startsAdding: Bool = false) {
        self.entry = entry
        _keys = keys
        _isAdding = State(initialValue: startsAdding)
    }

    var body: some View {
        let ring = KeyRing(keys)
        VStack(spacing: 2) {
            OptionRow(entry) {
                Button {
                    withAnimation(Motion.layout) { isAdding = true }
                } label: {
                    Label("Ajouter une clé", systemImage: "plus")
                }
                .buttonStyle(.secondary)
                .disabled(isAdding)
            }
            if isAdding { form.transition(.opacity) }
            ForEach(Array(ring.lines.enumerated()), id: \.element) { index, line in
                KeyRow(line: line) {
                    var ring = ring
                    ring.remove(at: index)
                    withAnimation(Motion.layout) { keys = ring.text }
                }
                .transition(.opacity)
            }
        }
    }

    private var form: some View {
        HStack(alignment: .top, spacing: 8) {
            CheckedEntry(title: "Nouvelle clé publique", text: $typed, prompt: "ssh-ed25519 AAAA… nom", fault: fault)
                .focused($isTyping)
                .onSubmit(add)
                .onAppear { isTyping = true }
            Button("Ajouter", action: add)
                .buttonStyle(.secondary)
                .disabled(KeyRing.read(typed) == nil)
            IconButton(symbol: "xmark", title: "Annuler") { withAnimation(Motion.layout) { (isAdding, typed) = (false, "") } }
        }
        .padding(.vertical, 7)
    }

    private var fault: String? {
        if typed.isEmpty || KeyRing.read(typed) != nil { return nil }
        return typed.contains("PRIVATE KEY") ? "C’est la clé privée, à ne donner à personne. Il faut celle du fichier .pub" : "Une clé publique entière, comme dans un fichier .pub"
    }

    private func add() {
        var ring = KeyRing(keys)
        guard ring.add(typed) else { return }
        withAnimation(Motion.layout) {
            keys = ring.text
            (isAdding, typed) = (false, "")
        }
    }
}

/// Whose key it is, and enough to tell it from another.
private struct KeyRow: View {
    let line: String
    let remove: () -> Void

    var body: some View {
        let key = PublicKey(line)
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(key.map { $0.comment.isEmpty ? "Sans nom" : $0.comment } ?? line).font(.label).foregroundStyle(Theme.ink)
                Text(key.map { "\($0.kind)   \($0.fingerprint)" } ?? "Illisible ici").font(.small).monospacedDigit().foregroundStyle(Theme.secondary)
            }
            .lineLimit(1)
            .truncationMode(.middle)
            .textSelection(.enabled)
            Spacer(minLength: 12)
            IconButton(symbol: "minus", title: "Retirer cette clé", action: remove)
        }
        .frame(minHeight: 44)
        // Under the name of the row they belong to.
        .padding(.leading, 42)
    }
}
