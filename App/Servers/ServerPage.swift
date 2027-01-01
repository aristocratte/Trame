import ProxmoxKit
import SwiftUI

/// A server as a whole: what deserves a look, what it has left, and its machines.
struct ServerPage: View {
    let session: ServerSession
    let snapshot: ClusterSnapshot

    /// The one chosen on any page about a host.
    @AppStorage("host") private var host = ""
    @State private var refusal: String?
    @State private var chosen: Set<Machine.ID> = []
    /// The machines that no scheduled backup takes, once that is known.
    @State private var unplanned: Set<Machine.ID>?
    @Environment(Navigator.self) private var navigator

    private var node: Node? { snapshot.nodes.first { $0.id == host } ?? snapshot.nodes.first }

    var body: some View {
        let points = Attention.all(in: snapshot, tasks: session.tasks, unplanned: unplanned, now: session.link.recordedAt ?? .now)
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: session.name, state: state, facts: facts) {
                IconTile(symbol: "server.rack", tint: state.color, side: 42)
            } commands: {
                if snapshot.nodes.count > 1, let node {
                    PickerField(title: "Serveur", selection: Binding { node.id } set: { host = $0 }, choices: snapshot.nodes.map { Choice($0.id, $0.id) }).frame(width: 148)
                }
                Button { navigator.openNewMachine() } label: { Label("Nouvelle machine", systemImage: "plus") }
                    .buttonStyle(.primary)
                if let node { HostCommands(session: session, snapshot: snapshot, node: node, refusal: $refusal) }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.block) {
                    if let refusal { RefusalNotice(reason: refusal) { self.refusal = nil } }
                    if !points.isEmpty { AttentionBlock(points: points).transition(.opacity) }
                    if let node { HostUsage(session: session, snapshot: snapshot, node: node) }
                    Block(title: "Machines", detail: String(snapshot.machines.count)) {
                        MachineTable(session: session, snapshot: snapshot, chosen: $chosen) { navigator.open(.machine($0)) }
                    }
                    if let node { HostNotesBlock(link: session.link.parts.overview, node: node.id) }
                }
                .padding(.horizontal, Spacing.page)
                .padding(.top, 14)
                .padding(.bottom, Spacing.page)
                .animation(Motion.layout, value: points.map(\.id))
            }
            .scrollIndicators(.never)
            .overlay(alignment: .bottom) { if !chosen.isEmpty { CrowdBar(session: session, snapshot: snapshot, chosen: $chosen) } }
        }
        // One that is gone is not chosen any more.
        .onChange(of: snapshot.machines.map(\.id)) { _, machines in chosen.formIntersection(machines) }
        // It changes with the machines, and with the jobs that are set up on another page.
        .task(id: snapshot.machines.map(\.id)) {
            while !Task.isCancelled {
                if let found = try? await session.link.parts.overview.machinesWithoutBackupJob() { unplanned = found }
                try? await Task.sleep(for: .seconds(60), tolerance: .seconds(10))
            }
        }
    }

    private var state: (text: String, color: Color) {
        // A copy must not pass for the server itself.
        if let date = session.link.recordedAt { return ("Copie du \(date.precise)", Theme.warning) }
        if session.failure != nil { return ("Injoignable", Theme.danger) }
        return snapshot.nodes.contains { snapshot.isStarting($0.id) } ? ("Démarrage en cours", Theme.accent) : ("En ligne", Theme.good)
    }

    private var facts: [String] {
        [
            session.version.map { "Proxmox VE \($0)" },
            snapshot.loads.map(\.uptime).min().map { "Démarré il y a \($0.coarse)" },
        ].compactMap(\.self)
    }
}

extension NodeDetails.Processor {
    /// `Intel Core i5-10500T`, without what every model says.
    var name: String {
        model.replacing(/\((R|TM)\)/, with: "").replacing(#/ (CPU|[0-9]+-Core Processor).*$/#, with: "")
    }
}

extension ClusterSnapshot {
    var loads: [Node.Load] {
        nodes.compactMap { if case .online(let load) = $0.state { load } else { nil } }
    }
}
