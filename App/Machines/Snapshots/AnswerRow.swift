import SwiftUI

/// A question that fits on a line of a sheet: what it is about on the left, what answers it on the right.
struct AnswerRow<Control: View>: View {
    let title: String
    let symbol: String
    var tint: Color?
    @ViewBuilder let control: Control

    var body: some View {
        HStack(spacing: 12) {
            IconTile(symbol: symbol, tint: tint, side: 30)
            Text(title)
                .font(.label)
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
            Spacer(minLength: 0)
            HStack(spacing: 8) { control }
        }
        .frame(minHeight: 44)
    }
}
