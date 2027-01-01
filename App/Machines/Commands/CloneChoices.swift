import ProxmoxKit
import SwiftUI

/// Where the copy goes, with the room it leaves there.
struct StorageChoice: View {
    let storages: [Storage]
    /// Where the disks of the original are.
    let original: Set<String>
    /// Of what is copied, in bytes.
    let size: Int64
    /// `nil`: where the original is.
    @Binding var selection: String?

    var body: some View {
        ChoiceGrid(minimum: 160) {
            // Disks spread over several storages can also stay spread.
            if original.count > 1 {
                ChoiceCard(title: "Les mêmes", detail: original.sorted().joined(separator: ", "), isSelected: selection == nil) { selection = nil } picture: {
                    HStack(spacing: 10) {
                        ForEach(original.sorted(), id: \.self) { _ in Image(systemName: "internaldrive").font(.system(size: 22)) }
                    }
                    .foregroundStyle(selection == nil ? Theme.accent : Theme.secondary)
                }
            }
            ForEach(storages) { storage in
                let name = original == [storage.name] ? nil : storage.name
                StorageCard(storage: storage, added: size, isSelected: selection == name) { selection = name }
            }
        }
    }
}

/// The disks of the template in grey, what is written for the clone in orange.
struct CopyPicture: View {
    let isFull: Bool

    var body: some View {
        HStack(spacing: 18) {
            stack { _ in Theme.muted }
            Image(systemName: isFull ? "arrow.right" : "link")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.secondary)
                .frame(width: 16)
            stack { isFull || $0 == 0 ? Theme.accent : Theme.track }
        }
    }

    private func stack(_ color: @escaping (Int) -> Color) -> some View {
        VStack(spacing: 4) {
            ForEach(0..<4) { layer in
                RoundedRectangle(cornerRadius: 3).fill(color(layer)).frame(width: 46, height: 9)
            }
        }
    }
}

/// A moment to start from. Lower than a card with a picture: there can be many.
struct MomentCard: View {
    let title: String
    let detail: String
    let symbol: String
    let isSelected: Bool
    let select: () -> Void

    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: select) {
            HStack(spacing: 11) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(isSelected ? Theme.accent : isEnabled ? Theme.secondary : Theme.track)
                    .frame(width: 32, height: 32)
                    .background(Theme.page, in: .rect(cornerRadius: Radius.control))
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.label)
                        .foregroundStyle(isEnabled ? Theme.ink : Theme.muted)
                    Text(detail)
                        .font(.small)
                        .monospacedDigit()
                        .foregroundStyle(Theme.secondary)
                }
                .lineLimit(1)
                .truncationMode(.middle)
                Spacer(minLength: 4)
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 15))
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(Theme.onAccent, Theme.accent)
                    .opacity(isSelected ? 1 : 0)
            }
            .padding(.leading, 8)
            .padding(.trailing, 12)
            .frame(height: 48)
            .background(isHovered && !isSelected && isEnabled ? Theme.controlHover : Theme.control, in: .rect(cornerRadius: Radius.tile))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.tile)
                    .strokeBorder(Theme.accent, lineWidth: 2)
                    .opacity(isSelected ? 1 : 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(Undimmed())
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
        .animation(Motion.state, value: isSelected)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// A plain button fades when it is disabled, and this one still has something to say then.
    private struct Undimmed: ButtonStyle {
        func makeBody(configuration: ButtonStyleConfiguration) -> some View { configuration.label }
    }
}
