import ProxmoxKit
import SwiftUI

/// What there is to know about a host, in its owner's words.
struct HostNotesBlock: View {
    let link: any HostOverviewLink
    let node: Node.ID

    @State private var notes: Reading<HostNotes> = .pending
    @State private var draft: String?
    @State private var refusal: String?

    var body: some View {
        Block(title: "Notes") {
            VStack(alignment: .leading, spacing: 12) {
                if let refusal { Explanation(text: refusal) }
                switch notes {
                case .pending: Color.clear.frame(height: 1)
                case .failed(let reason): Explanation(text: reason)
                case .ready(let notes):
                    if let draft {
                        ParagraphEntry(title: "Notes", text: Binding { draft } set: { self.draft = $0 }, prompt: "Où est ce serveur, à quoi il sert…", lines: 4...22, opensFocused: true)
                    } else if notes.text.isEmpty {
                        Button { write(notes) } label: { Label("Écrire une note", systemImage: "plus") }.buttonStyle(.secondary)
                    } else {
                        NoteText(blocks: NoteBlock.blocks(of: notes.text)[...])
                    }
                }
            }
        } actions: {
            if let draft, let known = notes.value {
                Button("Annuler") { withAnimation(Motion.layout) { (self.draft, refusal) = (nil, nil) } }.buttonStyle(.quiet)
                Button("Enregistrer") { save(draft, over: known) }.buttonStyle(.primary).disabled(draft == known.text)
            } else if let notes = notes.value, !notes.text.isEmpty {
                Button("Modifier") { write(notes) }.buttonStyle(.quiet).padding(.trailing, -12)
            }
        }
        .task(id: node) {
            draft = nil
            await read()
        }
    }

    private func write(_ notes: HostNotes) { withAnimation(Motion.layout) { draft = notes.text } }

    private func save(_ text: String, over known: HostNotes) {
        Task {
            do throws(ProxmoxError) {
                try await link.write(notes: text, of: node, over: known)
                await read()
                withAnimation(Motion.layout) { (draft, refusal) = (nil, nil) }
            } catch {
                // What was typed stays.
                refusal = error.explanation
            }
        }
    }

    private func read() async {
        do throws(ProxmoxError) { notes = .ready(try await link.notes(of: node)) } catch { notes = .failed(error.explanation) }
    }
}
