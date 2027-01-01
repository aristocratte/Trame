import SwiftUI

/// A system on one line, to press.
struct OfferLine: View {
    let offer: SystemOffer
    /// What it is for, or its file.
    let detail: String
    /// At the end of the line.
    var note: String?
    var isSelected = false
    /// What Return would choose.
    var isFirst = false
    let press: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: press) {
            HStack(spacing: 12) {
                Text(offer.system.title)
                    .font(.label)
                    .foregroundStyle(isSelected ? Theme.accent : Theme.ink)
                    // One that nobody knows is only a file.
                    .frame(width: detail == offer.system.title ? nil : 164, alignment: .leading)
                if detail != offer.system.title { Text(detail).font(.text).foregroundStyle(Theme.secondary) }
                Spacer(minLength: 12)
                if let note {
                    Text(note).font(.small).monospacedDigit().foregroundStyle(Theme.secondary).fixedSize()
                } else if !offer.isStored {
                    Image(systemName: "arrow.down").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.secondary).opacity(isHovered ? 1 : 0)
                }
            }
            .lineLimit(1)
            .truncationMode(.middle)
            .padding(.horizontal, 10)
            .frame(height: 36)
            .background(isHovered || isFirst ? Theme.control : .clear, in: .rect(cornerRadius: Radius.control))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
        .padding(.horizontal, -10)
        .help(offer.explanation)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
