import ProxmoxKit
import SwiftUI

/// Who can do what on the machine.
struct AccessPage: View {
    let session: ServerSession
    let machine: Machine

    var body: some View {
        // Nothing of one machine may show under the name of another.
        AccessBoard(machine: machine, link: session.link)
            .id("\(machine.node)/\(machine.id)")
    }
}

private struct AccessBoard: View {
    let machine: Machine
    @State private var desk: AccessDesk
    @State private var giving: Giving?
    @Environment(\.appearsActive) private var isInFront
    @Environment(Navigator.self) private var navigator: Navigator?

    private struct Giving: Identifiable {
        let id = UUID()
        /// The one to replace. `nil` to give a new one.
        let grant: AccessGrant?
    }

    init(machine: Machine, link: any ServerLink) {
        self.machine = machine
        _desk = State(initialValue: AccessDesk(machine: machine, link: link))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.block) {
            if let refusal = desk.state.refusal {
                RefusalNotice(reason: refusal.reason) { desk.state.dismissRefusal() }
            }
            switch desk.state.reading {
            case .pending: Color.clear.frame(height: 1)
            // Not being allowed to see who has access is not the same as nobody having any.
            case .failed(let reason): FailedReading(title: "Qui a accès", reason: reason) { await desk.load() }
            case .ready: list(of: desk.state.value ?? [])
            }
        }
        .animation(Motion.layout, value: desk.state.refusal?.reason)
        // Again when the window comes back in front: somebody may have been added from the browser.
        .task(id: isInFront) { await desk.load() }
        .sheet(item: $giving) { GiveAccessSheet(desk: desk, machine: machine, replaced: $0.grant) }
    }

    private func list(of grants: [AccessGrant]) -> some View {
        Block(title: "Qui a accès", detail: String(grants.count + 1)) {
            VStack(spacing: 2) {
                // Never written anywhere, and always true.
                AccessRow(holder: .administrator, title: AccessSummary.administrator.title, detail: AccessSummary.administrator.detail, role: nil, share: 1, origin: nil) { EmptyView() }
                ForEach(grants) { row(for: $0) }
            }
            if grants.isEmpty { nobodyElse }
        } actions: {
            if !grants.isEmpty { giveButton }
        }
    }

    private func row(for grant: AccessGrant) -> some View {
        let meaning = desk.meaning(of: grant.role)
        let isOwn = grant.isOwn(to: machine)
        return AccessRow(
            holder: grant.holder, title: meaning?.title ?? grant.role, detail: meaning?.detail, role: meaning == nil ? nil : grant.role,
            share: meaning?.share, origin: isOwn ? nil : grant.place.origin().sentence
        ) {
            if isOwn {
                IconButton(symbol: "pencil", title: "Changer le rôle", isFilled: false) { giving = Giving(grant: grant) }
                    .disabled(desk.roles.isEmpty)
                RemoveButton(title: "Retirer", question: "Retirer cet accès à \(grant.holder.title)\u{00A0}?", consequence: meaning?.detail) { desk.revoke(grant) }
            }
        }
        .transition(.opacity)
    }

    @ViewBuilder private var nobodyElse: some View {
        if desk.directory.value?.others.isEmpty == true {
            EmptyLine(symbol: "person.badge.plus", text: "Personne d’autre n’a de compte sur ce serveur") {
                Button("Ouvrir les comptes") { navigator?.open(.host(.accounts)) }.buttonStyle(.primary)
            }
        } else {
            EmptyLine(symbol: "person.badge.plus", text: "Personne d’autre n’a accès à \(machine.name)") { giveButton }
        }
    }

    private var giveButton: some View {
        Button { giving = Giving(grant: nil) } label: { Label("Donner un accès", systemImage: "plus") }
            .buttonStyle(.primary)
    }
}

extension AccessDirectory {
    /// Everybody a role changes something for: the administrator can do everything already.
    var others: [AccessHolder] { holders.filter { $0 != .administrator } }
}
