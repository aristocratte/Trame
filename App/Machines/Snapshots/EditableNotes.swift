import ProxmoxKit
import SwiftUI

/// Notes to read, and to change where they are.
struct EditableNotes: View {
    /// What shows while nobody changes them.
    let notes: String?
    @Binding var isEditing: Bool
    /// The whole of them, since what shows can be cut: saving what was not read would erase it.
    let read: () async throws(ProxmoxError) -> String
    let save: (String) async throws(ProxmoxError) -> Void

    @State private var original: Reading<String> = .pending
    @State private var draft = ""
    @State private var isSaving = false
    @State private var refusal: String?

    var body: some View {
        if isEditing {
            VStack(alignment: .leading, spacing: 0) {
                // It takes a fraction of a second to read them: nothing moves until then.
                if case .pending = original { resting } else { editor }
            }
            .task { await open() }
        } else {
            resting
        }
    }

    @ViewBuilder private var resting: some View {
        if let notes {
            Text(notes)
                .font(.text)
                .lineSpacing(3)
                .foregroundStyle(Theme.secondary)
                .textSelection(.enabled)
                .frame(maxWidth: 640, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 10) {
            if case .failed(let reason) = original {
                Explanation(text: reason)
            } else {
                ParagraphEntry(title: "Notes", text: $draft, opensFocused: true)
            }
            if let refusal { Explanation(text: refusal) }
            HStack(spacing: 8) {
                Button("Enregistrer") { Task { await write() } }
                    .buttonStyle(.primary)
                    .disabled(original.value == nil || original.value == draft)
                Button("Annuler") { withAnimation(Motion.layout) { isEditing = false } }
                    .buttonStyle(.quiet)
                    .keyboardShortcut(.cancelAction)
            }
        }
        .disabled(isSaving)
        .frame(maxWidth: 560)
        .padding(.vertical, 6)
    }

    private func open() async {
        (original, refusal) = (.pending, nil)
        do {
            let whole = try await read()
            (draft, original) = (whole, .ready(whole))
        } catch {
            original = .failed(error.explanation)
        }
    }

    private func write() async {
        isSaving = true
        defer { isSaving = false }
        do {
            try await save(draft.trimmingCharacters(in: .whitespacesAndNewlines))
            withAnimation(Motion.layout) { isEditing = false }
        } catch {
            refusal = error.explanation
        }
    }
}
