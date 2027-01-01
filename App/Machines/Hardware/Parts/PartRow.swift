import ProxmoxKit
import SwiftUI

/// Something plugged into a machine, on one line: what it is, a few facts, what can be done to it.
/// Once taken away it stays there, struck out, until that is applied: it can still be kept.
struct PartRow<Facts: View, Actions: View>: View {
    let file: MachineFile
    /// The option it is written in.
    let option: String
    let symbol: String
    let title: String
    /// Under the title, one after the other.
    let details: [String]
    /// What becomes of it when it is taken away.
    var farewell = "Sera retiré"
    /// It does not come back.
    var isLossy = false
    @ViewBuilder let facts: Facts
    @ViewBuilder let actions: Actions

    @State private var isHovered = false

    var body: some View {
        let presence = file.inventory.presence(of: option)
        let isLeaving = presence == .leaving || presence == .leavingAtRestart
        HStack(spacing: 12) {
            IconTile(symbol: symbol, tint: presence == .planned ? Theme.accent : nil)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(title)
                        .font(.label)
                        .strikethrough(isLeaving)
                        .foregroundStyle(isLeaving ? Theme.secondary : Theme.ink)
                    ChangeMark(option: option)
                }
                Text(details.joined(separator: "   "))
                    .font(.small)
                    .monospacedDigit()
                    .foregroundStyle(Theme.secondary)
                    .textSelection(.enabled)
                    .help(details.joined(separator: "\n"))
            }
            .lineLimit(1)
            .truncationMode(.tail)
            Spacer(minLength: 16)
            if isLeaving {
                Text(presence == .leaving ? farewell : "\(farewell) au redémarrage")
                    .font(.text)
                    .foregroundStyle(isLossy ? Theme.danger : Theme.secondary)
                    .lineLimit(1)
                    .fixedSize()
                Button("Garder") { withAnimation(Motion.state) { file.keep(option) } }
                    .buttonStyle(.secondary)
            } else {
                facts
                HStack(spacing: 8) { actions }
            }
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 54)
        .background(isHovered ? Theme.well : .clear, in: .rect(cornerRadius: Radius.tile))
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
        .padding(.horizontal, -10)
        .animation(Motion.state, value: presence)
    }
}

/// A command of a menu. When it cannot be used now, the reason is under its name.
struct CommandItem: View {
    let title: String
    let symbol: String
    var obstacle: String?
    let perform: () -> Void

    var body: some View {
        Button(action: perform) {
            Label(title, systemImage: symbol).labelStyle(.titleAndIcon)
            if let obstacle { Text(obstacle) }
        }
        .disabled(obstacle != nil)
    }
}
