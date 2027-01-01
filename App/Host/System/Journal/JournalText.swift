import SwiftUI

/// The lines of a journal in three columns: when, who, what. The end stays in view while more comes, unless somebody has gone up to read.
struct JournalText: View {
    let entries: [JournalDesk.Entry]
    @State private var isFollowing = true

    private static let whole = "journal"

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 5) {
                    ForEach(entries.indices, id: \.self) { index in
                        let line = entries[index].line
                        if !line.day.isEmpty, index == 0 || entries[index - 1].line.day != line.day {
                            Text(line.frenchDay).font(.label).foregroundStyle(Theme.secondary).padding(.top, index == 0 ? 0 : 12).padding(.bottom, 3)
                        }
                        if line.isRestart { Text("Le serveur a redémarré").font(.label).foregroundStyle(Theme.accent).padding(.vertical, 6) } else { row(entries[index]) }
                    }
                }
                .font(.code)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .id(Self.whole)
            }
            .defaultScrollAnchor(.bottom, for: .initialOffset)
            .onScrollPhaseChange { _, phase, scroll in
                if phase == .idle { isFollowing = scroll.geometry.visibleRect.maxY > scroll.geometry.contentSize.height - 24 }
            }
            .onChange(of: entries.last?.id) { if isFollowing { proxy.scrollTo(Self.whole, anchor: .bottom) } }
        }
    }

    private func row(_ entry: JournalDesk.Entry) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(entry.line.time).foregroundStyle(Theme.muted).frame(width: 60, alignment: .leading)
            Text(entry.line.program).foregroundStyle(Theme.secondary).lineLimit(1).truncationMode(.middle).frame(width: 126, alignment: .leading)
            Text(entry.line.message).foregroundStyle(entry.line.tone.color).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
