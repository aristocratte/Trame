import SwiftUI

/// Something to start from: its version in large figures, its name below.
///
/// Shaped like `ChoiceCard`, and lower: a row of them is only the first question of a form.
struct SystemCard: View {
    enum Picture: Hashable {
        /// `13`, and what tells it from another `13`.
        case version(String, nuance: String?)
        case symbol(String)
    }

    let title: String
    let picture: Picture
    let isSelected: Bool
    /// The host does not have it yet.
    var isToFetch = false
    let select: () -> Void

    static let height = 106.0
    @State private var isHovered = false

    var body: some View {
        Button(action: select) {
            VStack(spacing: 0) {
                drawing
                    .frame(maxWidth: .infinity)
                    .frame(height: 64)
                    .background(Theme.page, in: .rect(cornerRadius: Radius.tile - 2))
                HStack(spacing: 2) {
                    Text(title)
                        .font(.label)
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    mark
                }
                .padding(.horizontal, 8)
                .frame(height: 34)
            }
            .padding(4)
            .background(isHovered && !isSelected ? Theme.controlHover : Theme.control, in: .rect(cornerRadius: Radius.tile + 2))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.tile + 2)
                    .strokeBorder(Theme.accent, lineWidth: 2)
                    .opacity(isSelected ? 1 : 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
        .animation(Motion.state, value: isSelected)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenTitle)
        .accessibilityValue(isToFetch ? "À télécharger" : "")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var spokenTitle: String {
        if case .version(let version, let nuance) = picture { [title, version, nuance].compactMap(\.self).joined(separator: " ") } else { title }
    }

    @ViewBuilder private var drawing: some View {
        switch picture {
        case .version(let version, let nuance):
            VStack(spacing: 0) {
                Text(version)
                    .font(.system(size: 30, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(isSelected ? Theme.accent : Theme.ink)
                if let nuance { Text(nuance).font(.small).foregroundStyle(Theme.secondary) }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 8)
        case .symbol(let name):
            Image(systemName: name)
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(isSelected ? Theme.accent : Theme.secondary)
        }
    }

    /// Always takes its place: a name does not get shorter because its card is chosen.
    private var mark: some View {
        ZStack {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 15))
                .symbolRenderingMode(.palette)
                .foregroundStyle(Theme.onAccent, Theme.accent)
                .opacity(isSelected ? 1 : 0)
            Image(systemName: "arrow.down")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Theme.secondary)
                .opacity(isToFetch && !isSelected ? 1 : 0)
        }
    }
}

extension SystemCard {
    init(_ offer: SystemOffer, among others: [SystemOffer], isSelected: Bool, select: @escaping () -> Void) {
        let system = offer.system
        self.init(
            title: system.name,
            picture: system.version.map { .version($0, nuance: system.nuance(among: others.map(\.system))) } ?? .symbol(offer.symbol),
            isSelected: isSelected, isToFetch: !offer.isStored, select: select
        )
    }
}

extension SystemOffer {
    /// For a system that has no version to show.
    var symbol: String { system.application?.use.symbol ?? (id.contains(":iso/") ? "opticaldisc" : "shippingbox") }

    /// `À télécharger, 662 Mo`, and the file itself.
    var explanation: String {
        [[isStored ? nil : "À télécharger", size.map(Amount.text)].compactMap(\.self).joined(separator: ", "), id.fileName].joined(separator: "\n")
    }
}
