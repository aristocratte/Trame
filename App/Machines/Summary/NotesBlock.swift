import ProxmoxKit
import SwiftUI

/// What the machine is for, in its owner's words, and what it is filed under.
struct NotesBlock: View, OptionHolder {
    let snapshot: ClusterSnapshot
    let machine: Machine
    let file: MachineFile

    private static let notes = OptionEntry(.notes, "Notes", "note.text", keywords: "description commentaire markdown mémo")
    private static let tags = OptionEntry(.tags, "Étiquettes", "tag", keywords: "tags mots-clés classer")

    static func entries(for kind: Machine.Kind) -> [OptionEntry] { [notes, tags] }

    @State private var isWriting = false
    /// What has been typed here last. Anything else in its place means that it was discarded.
    @State private var typed: String?

    var body: some View {
        let notes = file[.notes].trimmingCharacters(in: .whitespacesAndNewlines)
        let hasNone = notes.isEmpty && !isWriting
        Block(title: Self.notes.title) {
            VStack(alignment: .leading, spacing: 16) {
                if file.setup.value != nil {
                    Group {
                        if isWriting {
                            ParagraphEntry(title: "Notes", text: text, prompt: "À quoi sert cette machine\u{00A0}?", lines: 4...22, opensFocused: true)
                        } else if !hasNone {
                            ReadableNote(source: notes)
                        }
                    }
                    .found(around: [Self.notes])
                    TagEditor(tags: file.binding(.tags), known: known, writeNote: hasNone ? { write() } : nil)
                        .found(around: hasNone ? [Self.notes, Self.tags] : [Self.tags])
                }
            }
        } actions: {
            ChangeMark(Self.notes)
            Group {
                if isWriting {
                    Button("Aperçu") { withAnimation(Motion.layout) { isWriting = false } }
                } else if !notes.isEmpty {
                    Button("Modifier", action: write)
                }
            }
            .buttonStyle(.quiet)
            .padding(.trailing, -12)
        }
        .onChange(of: file[.notes]) { _, new in if isWriting, new != typed { isWriting = false } }
        .onChange(of: file.isApplying) { if !file.isApplying, file.refusal == nil { isWriting = false } }
    }

    private func write() {
        withAnimation(Motion.layout) { isWriting = true }
    }

    private var text: Binding<String> {
        Binding { file[.notes] } set: { new in
            typed = new
            file[.notes] = new
        }
    }

    /// The tags of the other machines, the most used first.
    private var known: [String] {
        Dictionary(grouping: snapshot.machines.filter { $0.id != machine.id }.flatMap(\.tags)) { $0 }
            .sorted { ($1.value.count, $0.key) < ($0.value.count, $1.key) }
            .map(\.key)
    }
}

/// Its opening, when it is long, and the rest one press away.
private struct ReadableNote: View {
    let source: String
    @State private var isUnfolded = false

    var body: some View {
        let blocks = NoteBlock.blocks(of: source)
        let opening = NoteBlock.opening(of: blocks)
        VStack(alignment: .leading, spacing: 4) {
            NoteText(blocks: isUnfolded ? blocks[...] : opening)
            if opening.count < blocks.count {
                Button(isUnfolded ? "Réduire" : "Tout lire") { withAnimation(Motion.layout) { isUnfolded.toggle() } }
                    .buttonStyle(.quiet)
                    // Its words start where the note does.
                    .padding(.leading, -12)
            }
        }
    }
}

extension View {
    /// Lit by the search with the room around that a row has and a text does not.
    fileprivate func found(around entries: [OptionEntry]) -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 8)
            .found(by: entries)
            .padding(.vertical, -8)
    }
}
