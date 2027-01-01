import SwiftUI

/// The server on show, and the way to another.
struct ServerSwitcher: View {
    let current: ServerSession.ID
    let select: (ServerSession.ID) -> Void

    @Environment(ServerLibrary.self) private var library
    @State private var isOpen = false
    @State private var isHovered = false

    var body: some View {
        let standing = library.standing(of: current)
        Button { isOpen.toggle() } label: {
            HStack(spacing: 9) {
                Image(systemName: "server.rack")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.onAccent)
                    .frame(width: 28, height: 28)
                    .background(Theme.accent, in: .rect(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 1) {
                    Text(standing.name)
                        .font(.blockTitle)
                        .foregroundStyle(Theme.ink)
                    if let remark = standing.remark {
                        Text(remark.text)
                            .font(.small)
                            .foregroundStyle(remark.color)
                    }
                }
                .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.secondary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 7)
            .frame(height: 44)
            .background(isHovered || isOpen ? Theme.block : .clear, in: .rect(cornerRadius: 10))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
        .popover(isPresented: $isOpen, arrowEdge: .bottom) { ServerList(current: current, library: library, select: select) }
        .accessibilityLabel("Serveur \(standing.name)")
        .accessibilityValue(standing.remark?.text ?? "")
    }
}

extension ServerSession {
    /// `8.4.21`
    var version: String? {
        snapshot?.nodes.first.flatMap { nodeDetails[$0.id] }?.proxmoxVersion
    }
}
