import ProxmoxKit
import SwiftUI

/// A terminal of the server itself, in its frame.
struct HostTerminal: View {
    let session: ServerSession
    let shell: HostShell

    @State private var hasKeyboard = false
    @FocusState private var isWanted: Bool
    @Environment(\.appearsActive) private var isInFront
    @Environment(\.connectServer) private var connectServer

    var body: some View {
        let isLive = shell.call?.stage == .live
        // What was there is still worth reading, under what is said about it.
        let isLeft = !isLive && shell.call?.hasShown == true
        ConsoleFrame(isLit: hasKeyboard && isInFront && isLive) {
            if isLive, case .terminal(let terminal, _)? = shell.call?.face {
                HStack(spacing: 12) {
                    Text(terminal.title.isEmpty ? shell.host : terminal.title)
                        .font(.blockTitle)
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                        .padding(.leading, 8)
                    Spacer(minLength: 0)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 0) { TerminalTools(terminal: terminal, areNamed: true) }
                        HStack(spacing: 4) { TerminalTools(terminal: terminal, areNamed: false) }
                    }
                }
                .frame(height: 30)
                .padding(10)
            }
        } screen: {
            ZStack {
                if let call = shell.call {
                    ConsoleFace(face: call.face)
                        .focused($isWanted)
                        .background { KeyboardWatch(hasKeyboard: $hasKeyboard) }
                        .opacity(isLive ? 1 : isLeft ? 0.35 : 0)
                        .id(ObjectIdentifier(call))
                }
                if let notice {
                    ConsoleNoticeView(notice: notice, isAbove: isLeft) { step in
                        switch step {
                        case .connectServer: connectServer.map { connect in .act { connect() } }
                        case .reconnect, .retry: .act { dial() }
                        default: nil
                        }
                    }
                    .transition(.opacity)
                }
            }
            .animation(Motion.state, value: notice)
            .environment(\.colorScheme, .dark)
        }
        .task(id: ObjectIdentifier(shell)) { if shell.call == nil, session.link.recordedAt == nil { dial() } }
        .task(id: isLive) {
            guard isLive else { return }
            try? await Task.sleep(for: .milliseconds(80))
            isWanted = true
        }
    }

    private func dial() { shell.dial(over: session.link.parts.shell) }

    private var notice: ConsoleNotice? {
        if session.link.recordedAt != nil { return ConsoleNotice(symbol: "server.rack", title: "Une copie n’a pas de console", steps: [.connectServer]) }
        return switch shell.call?.stage {
        case .live: nil
        case nil, .connecting: ConsoleNotice(symbol: "cable.connector", title: "Connexion…", isWorking: true)
        case .ended(.hungUp): ConsoleNotice(symbol: shell.program == .upgrade ? "checkmark" : "rectangle.portrait.and.arrow.right", title: shell.program == .upgrade ? "Terminé" : "Session terminée", steps: shell.program == .upgrade ? [] : [.reconnect])
        case .ended(.broken(let reason)): ConsoleNotice(symbol: "cable.connector.slash", title: "Connexion perdue", detail: reason, steps: [.reconnect])
        case .ended(.refused(let reason)), .ended(.forbidden(let reason)): ConsoleNotice(symbol: "lock", title: "La console ne s’ouvre pas", detail: reason, steps: [.retry])
        }
    }
}
