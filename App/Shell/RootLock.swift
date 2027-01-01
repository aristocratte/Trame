import SwiftUI

/// Shows that root has been let in, and shows him out.
struct RootLock: View {
    let gate: RootGate
    @State private var isHovered = false

    var body: some View {
        if gate.isOpen {
            Button { withAnimation(Motion.state) { gate.close() } } label: {
                Image(systemName: "lock.open")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(isHovered ? Theme.accentHover : Theme.accent)
                    .frame(width: 30, height: 30)
                    .background(isHovered ? Theme.sidebarRowHover : .clear, in: .rect(cornerRadius: Radius.control))
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
            .help("Refermer l’accès root")
            .accessibilityLabel("Refermer l’accès root")
            .transition(.opacity)
        }
    }
}

extension View {
    /// On what is about one server: asks for the password of root when Proxmox wants it, and closes behind whoever goes to another server or forgets this one.
    func holdsRootGate(of session: ServerSession) -> some View {
        asksForRoot(session.rootGate, of: session.name)
            .task(id: ObjectIdentifier(session.rootGate)) { [gate = session.rootGate] in
                while !Task.isCancelled { try? await Task.sleep(for: .seconds(3600)) }
                gate.close()
            }
    }
}
