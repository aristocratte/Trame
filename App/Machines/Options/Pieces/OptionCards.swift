import SwiftUI

/// One thing to choose among cards: what it is above, the cards below.
struct OptionCards<Cards: View>: View {
    let entry: OptionEntry
    @ViewBuilder let cards: Cards

    init(_ entry: OptionEntry, @ViewBuilder cards: () -> Cards) {
        self.entry = entry
        self.cards = cards()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            OptionCaption(entry)
            EvenRows { cards }
        }
        .found(as: entry)
    }
}

/// The name of something too large for a row, with the mark a row would have.
struct OptionCaption: View {
    let entry: OptionEntry

    init(_ entry: OptionEntry) { self.entry = entry }

    var body: some View {
        HStack(spacing: 8) {
            Text(entry.title).font(.label).foregroundStyle(Theme.secondary)
            ChangeMark(entry)
        }
        .lineLimit(1)
    }
}

/// The mark of a block that is about one option, next to its title. Goes with its actions, and leaves them room.
struct TitleMark: View {
    let entry: OptionEntry

    init(_ entry: OptionEntry) { self.entry = entry }

    var body: some View {
        ChangeMark(entry)
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)
            .padding(.leading, -12)
    }
}

extension View {
    /// The search leads here for settings that the present state of the machine leaves nowhere else to show.
    func standsIn(for entries: [OptionEntry]) -> some View {
        background(alignment: .topLeading) {
            ForEach(entries) { Color.clear.frame(width: 1, height: 1).id($0.id) }
        }
    }
}
