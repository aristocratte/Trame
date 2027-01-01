import ProxmoxKit
import SwiftUI

/// Somebody, what they can do, and what can be changed about it.
struct AccessRow<Actions: View>: View {
    let holder: AccessHolder
    /// Who it is, when that says more than its name for Proxmox and its kind.
    var name: String?
    var about: String?
    let title: String
    let detail: String?
    /// As Proxmox calls it, next to the plain words.
    let role: String?
    /// How much it allows, 0 to 1.
    let share: Double?
    /// Where it comes from, when it is not from here: that is where it changes.
    let origin: String?
    /// Whether it belongs to the one above it.
    var isBelow = false
    @ViewBuilder let actions: Actions
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 12) {
            HolderTile(holder: holder)
            VStack(alignment: .leading, spacing: 2) {
                Text(name ?? holder.title)
                    .font(.label)
                    .foregroundStyle(Theme.ink)
                Text(about ?? holder.detail)
                    .font(.small)
                    .foregroundStyle(Theme.secondary)
            }
            .truncationMode(.middle)
            .help(holder.name)
            // What it can do stays in line with the others.
            .frame(width: isBelow ? 190 - Self.indent : 190, alignment: .leading)
            PowerGauge(share: share ?? 0)
                .opacity(share == nil ? 0 : 1)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(title)
                        .font(.label)
                        .foregroundStyle(Theme.ink)
                    if let role {
                        Text(role)
                            .font(.small)
                            .foregroundStyle(Theme.secondary)
                    }
                }
                if let detail {
                    Text(detail)
                        .font(.small)
                        .foregroundStyle(Theme.secondary)
                        .help(detail)
                }
            }
            Spacer(minLength: 12)
            if let origin {
                Text(origin)
                    .font(.small)
                    .foregroundStyle(Theme.secondary)
                    .fixedSize()
            }
            HStack(spacing: 4) { actions }
        }
        .lineLimit(1)
        .padding(.leading, isBelow ? Self.indent : 0)
        .padding(.horizontal, 10)
        .frame(minHeight: 54)
        .background(isHovered ? Theme.well : .clear, in: .rect(cornerRadius: Radius.tile))
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
        .padding(.horizontal, -10)
        .accessibilityElement(children: .contain)
    }

    private static var indent: Double { 44 }
}

/// How much a role allows, in twelve strokes.
struct PowerGauge: View {
    let share: Double

    var body: some View {
        // Only what allows everything fills it.
        Ticks(share: share < 1 ? min(share, 11 / 12) : 1, color: Theme.accent).frame(width: 58)
    }
}
