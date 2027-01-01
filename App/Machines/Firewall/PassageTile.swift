import ProxmoxKit
import SwiftUI

/// What gets through in one direction, and what becomes of the rest.
struct PassageTile: View {
    let direction: FirewallRule.Direction
    let isOn: Bool
    let passage: Passage
    /// Symbols of what is at each end.
    let ends: (from: String, to: String)
    @Binding var policy: String

    var body: some View {
        let passage = isOn ? passage : .free
        SettingTile(entry: direction == .incoming ? FirewallOption.incomingPolicy : FirewallOption.outgoingPolicy, title: direction.title, symbol: direction.symbol) {
            EmptyView()
        } content: {
            PassageSummary(passage: passage)
            WallPicture(isOn: isOn, passage: passage, ends: ends)
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                // What is chosen before the firewall is on only counts once it is.
                Text(isOn ? "Le reste est" : "Le reste sera")
                    .font(.small)
                    .foregroundStyle(Theme.secondary)
                    .fixedSize()
                Spacer(minLength: 0)
                PolicyChoice(title: "Le reste, \(direction.title.lowercased())", policy: $policy)
            }
        }
    }
}

/// As many names as there is room for.
private struct PassageSummary: View {
    let passage: Passage

    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach(Array((1...max(1, passage.exceptions)).reversed()), id: \.self) { limit in
                Text(passage.summary(naming: limit)).fixedSize()
            }
            Text(passage.summary(naming: 1)).truncationMode(.tail)
        }
        .font(.system(size: 17, weight: .semibold))
        .foregroundStyle(Theme.ink)
        .lineLimit(1)
        .frame(height: 28)
        .contentTransition(.opacity)
        .help(passage.summary(naming: .max))
    }
}

/// What becomes of what no rule is about.
private struct PolicyChoice: View {
    let title: String
    @Binding var policy: String

    var body: some View {
        ViewThatFits(in: .horizontal) {
            Segments(choices: Verdict.allCases.map { Choice($0.rawValue, $0.outcome) }, selection: $policy)
            PickerField(title: title, selection: $policy, choices: Verdict.allCases.map { Choice($0.rawValue, $0.outcome) }).frame(width: 110)
        }
        .help(Verdict.help)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}

/// The frame of the figures of a summary, for something to set.
struct SettingTile<Control: View, Content: View>: View {
    /// How the search leads here.
    let entry: OptionEntry
    let title: String
    let symbol: String
    var tint: Color?
    @ViewBuilder let control: Control
    @ViewBuilder let content: Content
    @Environment(Spotlight.self) private var spotlight: Spotlight?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(tint ?? Theme.secondary)
                    .contentTransition(.symbolEffect(.replace))
                Text(title)
                    .font(.label)
                    .foregroundStyle(Theme.secondary)
                Spacer(minLength: 8)
                control
            }
            .padding(.leading, 12)
            .padding(.trailing, 8)
            .frame(height: 34)
            VStack(alignment: .leading, spacing: 10) { content }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(12)
                .background(Theme.block, in: .rect(cornerRadius: Radius.tile))
        }
        .padding(4)
        .background(Theme.well, in: .rect(cornerRadius: Radius.block))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.block)
                .strokeBorder(Theme.accent, lineWidth: 1.5)
                .opacity(spotlight?.entry == entry.id ? 1 : 0)
                .animation(Motion.layout, value: spotlight?.entry)
        }
        .id(entry.id)
    }
}
