import ProxmoxKit
import SwiftUI

/// The servers of the app, and what can be done to the list: what the menu at the top of the sidebar opens on.
struct ServerList: View {
    let current: ServerSession.ID
    let library: ServerLibrary
    let select: (ServerSession.ID) -> Void
    @Environment(\.dismiss) private var dismiss
    /// The one whose name is being changed.
    @State private var renamed: SavedServer.ID?

    var body: some View {
        VStack(spacing: 2) {
            // The copy, until a server is known: there is nothing to change about it.
            if library.servers.isEmpty {
                ForEach(library.sessions) { session in
                    ServerLine(standing: ServerStanding(session), isCurrent: session.id == current) { go(to: session.id) }
                }
            }
            ForEach(library.servers) { server in
                if renamed == server.id {
                    RenameLine(server: server.saved, library: library) { renamed = nil }
                } else {
                    ServerLine(standing: ServerStanding(server), isCurrent: server.id == current) {
                        go(to: server.id)
                    } commands: {
                        Button("Renommer") { withAnimation(Motion.layout) { renamed = server.id } }
                        Button("Se reconnecter…") { leave { library.signInAgain(to: server.saved) } }
                        Button("Oublier…") { leave { library.askToForget(server.saved) } }
                    }
                }
            }
            ConnectLine { leave { library.connect() } }
        }
        .padding(8)
        .frame(width: 330)
    }

    private func go(to server: ServerSession.ID) { leave { select(server) } }

    private func leave(_ next: () -> Void) {
        dismiss()
        next()
    }
}

private struct ServerLine<Commands: View>: View {
    let standing: ServerStanding
    let isCurrent: Bool
    let select: () -> Void
    @ViewBuilder let commands: Commands
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 4) {
            Button(action: select) {
                HStack(spacing: 11) {
                    IconTile(symbol: "server.rack", tint: standing.tint, side: 32)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(standing.name).font(.label).foregroundStyle(Theme.ink)
                        Text(standing.summary).font(.small).monospacedDigit().foregroundStyle(Theme.secondary)
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                    if isCurrent {
                        Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.accent)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isCurrent ? .isSelected : [])
            if Commands.self != EmptyView.self {
                Menu { commands } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(isHovered ? Theme.ink : Theme.secondary)
                        .frame(width: 28, height: 32)
                        .contentShape(.rect)
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Renommer, oublier")
                .accessibilityLabel("Commandes \(standing.name.withDe)")
            }
        }
        .padding(8)
        .background(isHovered ? Theme.sidebarRowHover : .clear, in: .rect(cornerRadius: 10))
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
    }
}

extension ServerLine where Commands == EmptyView {
    init(standing: ServerStanding, isCurrent: Bool, select: @escaping () -> Void) {
        self.init(standing: standing, isCurrent: isCurrent, select: select) { EmptyView() }
    }
}

/// The name in the place where it is read. Return keeps it, Escape gives it up.
struct RenameLine: View {
    let server: SavedServer
    let library: ServerLibrary
    let done: () -> Void
    @State private var name = ""
    @State private var failure: String?
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 11) {
                IconTile(symbol: "pencil", side: 32)
                TextEntry(title: "Nom du serveur", text: $name, isRefused: flaw != nil)
                    .focused($isFocused)
                    .onSubmit(rename)
                IconButton(symbol: "checkmark", title: "Renommer", isFilled: false, action: rename)
                    .disabled(trimmed.isEmpty || flaw != nil)
            }
            if let remark = failure ?? flaw {
                Text(remark)
                    .font(.small)
                    .foregroundStyle(Theme.danger)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 43)
            }
        }
        .padding(8)
        .onExitCommand(perform: done)
        .onAppear {
            name = server.name
            isFocused = true
        }
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespaces) }
    private var flaw: String? { ServerName.flaw(in: trimmed, besides: library.names.filter { $0 != server.name }) }

    private func rename() {
        guard !trimmed.isEmpty, flaw == nil else { return }
        do {
            try library.rename(server.id, to: trimmed)
            done()
        } catch { failure = error.explanation }
    }
}

private struct ConnectLine: View {
    let connect: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: connect) {
            HStack(spacing: 11) {
                IconTile(symbol: "plus", tint: Theme.accent, side: 32)
                Text("Connecter un serveur…").font(.label).foregroundStyle(Theme.ink)
                Spacer(minLength: 0)
            }
            .padding(8)
            .background(isHovered ? Theme.sidebarRowHover : .clear, in: .rect(cornerRadius: 10))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
    }
}
