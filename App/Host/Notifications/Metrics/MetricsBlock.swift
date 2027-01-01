import ProxmoxKit
import SwiftUI

/// The databases the figures of the server are sent to.
struct MetricsBlock: View {
    let desk: NotificationsDesk
    let servers: [MetricServer]

    var body: some View {
        Block(title: "Mesures", detail: servers.isEmpty ? nil : String(servers.count)) {
            if servers.isEmpty {
                EmptyLine(symbol: "chart.xyaxis.line", text: "Les mesures du serveur restent chez lui") { add("Envoyer à InfluxDB ou Graphite") }
            } else {
                VStack(spacing: 2) { ForEach(servers) { MetricRow(desk: desk, server: $0) } }
            }
        } actions: {
            if !servers.isEmpty { add("Ajouter") }
        }
    }

    private func add(_ title: String) -> some View { Button { desk.sheet = .metrics(MetricDraft()) } label: { Label(title, systemImage: "plus") }.buttonStyle(.secondary) }
}

private struct MetricRow: View {
    let desk: NotificationsDesk
    let server: MetricServer

    var body: some View {
        ListRow(symbol: "chart.xyaxis.line", tint: server.isOn ? Theme.good : nil, title: server.id, detail: "\(server.kind.title)   \(server.server):\(server.port)") {
            if server.kind.isKnown { IconButton(symbol: "slider.horizontal.3", title: "Modifier") { desk.sheet = .metrics(MetricDraft(server)) } }
            Switch(title: "Active", isOn: Binding { server.isOn } set: { isOn in
                var new = server
                new.isOn = isOn
                desk.ask { [new] parts throws(ProxmoxError) in try await parts.notifications.change(server, to: new, token: "") }
            })
            OriginMenu(origin: .own, question: "Ne plus envoyer à \(server.id)\u{00A0}?", consequence: "Ce qu’il a déjà reçu y reste.") { desk.ask { parts throws(ProxmoxError) in try await parts.notifications.remove(server) } }
        }
    }
}

nonisolated extension MetricServer.Kind {
    var title: String {
        switch self {
        case .influx: "InfluxDB"
        case .graphite: "Graphite"
        case .other(let type): type
        }
    }

    var isKnown: Bool { if case .other = self { false } else { true } }
}
