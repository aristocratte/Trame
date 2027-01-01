import SwiftUI

/// All that a task has written. The end is what matters: it shows first, and stays in view while more comes, unless somebody has gone up to read.
struct LogText: View {
    /// `nil` until it has been read.
    let lines: [String]?

    @State private var isFollowing = true

    private static let whole = "journal"

    var body: some View {
        let written = lines ?? []
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 5) {
                    if written.isEmpty {
                        Text(lines == nil ? " " : "Rien d’écrit").foregroundStyle(Theme.secondary)
                    }
                    ForEach(written.indices, id: \.self) { index in
                        let line = LogLine(written[index])
                        Text("\(Text(line.prefix).foregroundStyle(Theme.muted))\(Text(line.text.isEmpty ? " " : line.text).foregroundStyle(line.tone.color))")
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .font(.code)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .id(Self.whole)
            }
            // One that fills any window need not be measured.
            .frame(idealHeight: written.count > 60 ? 3000 : nil)
            .defaultScrollAnchor(.bottom, for: .initialOffset)
            .onScrollPhaseChange { _, phase, scroll in
                if phase == .idle { isFollowing = scroll.geometry.visibleRect.maxY > scroll.geometry.contentSize.height - 24 }
            }
            .onChange(of: written.count) { if isFollowing { proxy.scrollTo(Self.whole, anchor: .bottom) } }
        }
    }
}

nonisolated extension LogLine.Tone {
    var color: Color {
        switch self {
        case .plain: Theme.ink
        case .good: Theme.good
        case .warning: Theme.warning
        case .failure: Theme.danger
        }
    }
}
