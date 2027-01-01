import ProxmoxKit
import SwiftUI

/// The words a machine is filed under: one to take away, others to add.
struct TagEditor: View {
    @Binding var tags: [String]
    /// Used elsewhere, offered while typing.
    let known: [String]
    /// The way to a first note, on the same line as long as there is none.
    let writeNote: (() -> Void)?

    @State private var isAdding = false
    @State private var typed = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Nothing above the field when there is nothing to show: it opens where the button was.
            if !tags.isEmpty || writeNote != nil || !isAdding {
                FlowRow(spacing: 6) {
                    if let writeNote {
                        Button(action: writeNote) { Label("Écrire une note", systemImage: "square.and.pencil") }.buttonStyle(.secondary)
                    }
                    ForEach(tags, id: \.self) { tag in
                        TagKey(name: tag) { withAnimation(Motion.state) { tags.removeAll { $0 == tag } } }
                    }
                    // Together, so that the mark never ends up alone on a line.
                    HStack(spacing: 8) {
                        if !isAdding {
                            Button(action: open) { Label("Étiquette", systemImage: "plus") }
                                .buttonStyle(.secondary)
                                .accessibilityLabel("Ajouter une étiquette")
                        }
                        ChangeMark(option: Setting<[String]>.tags.option)
                    }
                }
            }
            if isAdding {
                CheckedEntry(title: "Nouvelle étiquette", text: $typed, prompt: "Étiquette", check: TagName.check(typed))
                    .focused($isFocused)
                    .onSubmit { add(typed) }
                    .onExitCommand(perform: close)
                if !offered.isEmpty {
                    FlowRow(spacing: 6) {
                        ForEach(offered, id: \.self) { name in
                            Button { add(name) } label: { Label(name, systemImage: "plus") }.buttonStyle(.quiet)
                        }
                    }
                    // Their symbols start where the field does.
                    .padding(.leading, -2)
                }
            }
        }
        .onChange(of: isFocused) { if !isFocused, typed.isEmpty { close() } }
    }

    private var offered: [String] {
        let taken = Set(tags.map { $0.lowercased() })
        return Array(known.filter { !taken.contains($0.lowercased()) && (typed.isEmpty || $0.localizedCaseInsensitiveContains(typed)) }.prefix(6))
    }

    private func add(_ text: String) {
        guard let new = TagName.adding(text, to: tags) else { return }
        withAnimation(Motion.state) { tags = new }
        typed = ""
        isFocused = true
    }

    private func open() {
        withAnimation(Motion.state) { isAdding = true }
        isFocused = true
    }

    private func close() {
        typed = ""
        withAnimation(Motion.state) { isAdding = false }
    }
}

private struct TagKey: View {
    let name: String
    let remove: () -> Void
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 2) {
            Text(name)
                .font(.label)
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
            Button(action: remove) {
                Image(systemName: "xmark")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(isHovered ? Theme.ink : Theme.secondary)
                    .frame(width: 24, height: 30)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
            .help("Retirer")
            .accessibilityLabel("Retirer l’étiquette \(name)")
        }
        .padding(.leading, 11)
        .padding(.trailing, 2)
        .frame(height: 30)
        .background(Theme.control, in: .rect(cornerRadius: Radius.control))
    }
}
