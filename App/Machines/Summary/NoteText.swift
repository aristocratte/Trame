import SwiftUI

/// A note, laid out to be read.
struct NoteText: View {
    let blocks: ArraySlice<NoteBlock>

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(blocks) { block in
                draw(block).padding(.top, space(above: block))
            }
        }
        .font(.text)
        .foregroundStyle(Theme.ink)
        .lineSpacing(3)
        .tint(Theme.accent)
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        // A note comes from the server: it may lead to a page, not start something on this Mac.
        .environment(\.openURL, OpenURLAction { ["http", "https", "mailto"].contains($0.scheme?.lowercased()) ? .systemAction : .discarded })
    }

    @ViewBuilder private func draw(_ block: NoteBlock) -> some View {
        let text = Text(block.texts.first ?? "")
        switch block.kind {
        case .title(let level): text.font(.system(size: level == 1 ? 15 : 13, weight: .semibold))
        case .paragraph: text
        case .item(let marker, let depth):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(marker).monospacedDigit().foregroundStyle(Theme.secondary)
                text
            }
            .padding(.leading, Double(depth) * 16)
        case .quote: text.foregroundStyle(Theme.secondary).padding(.leading, 14)
        case .code:
            ScrollView(.horizontal) {
                text.font(.code).padding(10)
            }
            .scrollIndicators(.never)
            .background(Theme.well, in: .rect(cornerRadius: Radius.control))
        case .row(let isHeading):
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                ForEach(block.texts.indices, id: \.self) { cell in
                    Text(block.texts[cell]).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .foregroundStyle(isHeading ? Theme.secondary : Theme.ink)
        case .pause: Color.clear.frame(height: 4)
        }
    }

    private func space(above block: NoteBlock) -> Double {
        guard let index = blocks.firstIndex(where: { $0.id == block.id }), index > blocks.startIndex else { return 0 }
        return switch (blocks[index - 1].kind, block.kind) {
        case (.item, .item), (.row, .row): 5
        case (_, .title): 14
        case (.title, _): 5
        default: 9
        }
    }
}
