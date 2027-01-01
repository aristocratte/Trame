import ProxmoxKit
import SwiftUI

/// What a host has left, now and over time, and what it is made of. The figure chosen is drawn below.
struct HostUsage: View {
    let session: ServerSession
    let snapshot: ClusterSnapshot
    let node: Node

    @State private var choice = HistoryChoice()
    @State private var feed = UsageFeed()
    @Environment(Navigator.self) private var navigator

    private struct Subject: Hashable {
        let node: Node.ID
        let span: HistorySpan
    }

    var body: some View {
        let now = session.link.recordedAt ?? .now
        VStack(alignment: .leading, spacing: Spacing.block) {
            HStack(spacing: Spacing.block) {
                ForEach(Metric.allCases) { metric in
                    let figure = figure(metric, now: now)
                    KeyFigure(
                        title: metric.title, symbol: metric.symbol, value: figure.value, note: figure.note, share: figure.share, color: metric.color,
                        isSelected: choice.metric == metric
                    ) {
                        withAnimation(Motion.layout) { choice.metric = metric }
                    }
                    .help(figure.reference ?? "")
                }
            }
            SummaryColumns(isLevel: true) {
                if choice.metric == .disk { rooms } else {
                    HistoryBlock(
                        metric: choice.metric, trace: feed.trace, silence: "Aucune mesure pour l’instant", isLive: node.load != nil,
                        isRecorded: session.link.recordedAt != nil, span: $choice.span
                    )
                }
                HostFacts(node: node, details: session.nodeDetails[node.id])
            }
        }
        .task(id: Subject(node: node.id, span: choice.span)) {
            await feed.follow(UsageSource(host: node.id, from: session.link), over: choice.span)
        }
    }

    private func figure(_ metric: Metric, now: Date) -> UsageFigure {
        guard let load = node.load else { return UsageFigure(value: "–", note: "le serveur ne répond pas", share: nil) }
        switch metric {
        case .processor: return UsageFigure(value: Amount.percent(load.processor), note: "sur \(load.cores) threads", share: load.processor)
        case .memory: return UsageFigure(value: Amount.text(load.memory.used), note: "sur \(Amount.text(load.memory.total))", share: load.memory.fraction)
        case .network: return UsageFigure(speed: .network, lastHour: feed.lastHour, now: now)
        case .disk:
            let usage = storages.compactMap(\.usage).reduce(Usage(used: 0, total: 0)) { Usage(used: $0.used + $1.used, total: $0.total + $1.total) }
            if usage.total == 0 { return UsageFigure(value: "–", note: "aucune mesure récente", share: nil) }
            return UsageFigure(value: Amount.text(usage.used), note: "sur \(Amount.text(usage.total))", share: usage.fraction)
        }
    }

    private var storages: [Storage] { snapshot.storages.filter { $0.isShared || $0.node == node.id } }

    /// Proxmox does not measure how the disks of a host fill up as a whole: each of its storages does, on its own page.
    private var rooms: some View {
        Block(title: Metric.disk.title) {
            VStack(spacing: 2) {
                ForEach(storages) { storage in
                    ListRow(symbol: "internaldrive", title: storage.name, detail: storage.usage.map { "\(Amount.text($0.free)) libres sur \(Amount.text($0.total))" } ?? session.silence(of: storage).text) {
                        if let usage = storage.usage {
                            Ticks(share: usage.fraction, color: usage.isTight ? Theme.warning : Metric.disk.color).frame(minWidth: 48, maxWidth: 180).layoutPriority(-1)
                            Text(Amount.percent(usage.fraction)).font(.label).monospacedDigit().foregroundStyle(Theme.ink).frame(width: 48, alignment: .trailing)
                        }
                        Button("Ouvrir") { navigator.open(.storage(storage.id)) }.buttonStyle(.secondary)
                    }
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }
}

nonisolated extension Usage {
    /// Proxmox itself needs room to work, and a thin pool that fills up stops every machine on it.
    var isTight: Bool { fraction >= 0.85 }
}

nonisolated extension Node {
    var load: Load? {
        if case .online(let load) = state { load } else { nil }
    }
}

/// What a host is.
private struct HostFacts: View {
    let node: Node
    let details: NodeDetails?

    var body: some View {
        Block(title: "Hôte") {
            VStack(spacing: 2) {
                if let details {
                    FactRow(title: "Processeur", symbol: "cpu") { Text(details.processor.name) }
                    FactRow(title: "Cœurs", symbol: "square.grid.3x3") { Text("\(details.processor.cores), soit \(details.processor.threads) threads") }
                    FactRow(title: "Charge", symbol: "gauge.with.dots.needle.33percent") {
                        Text(details.loadAverage.map { $0.formatted(.number.precision(.fractionLength(2)).locale(.french)) }.joined(separator: "   "))
                    }
                    .help("Sur 1, 5 et 15 minutes. Au-delà de \(details.processor.threads), des programmes attendent leur tour.")
                    FactRow(title: "Swap", symbol: "arrow.left.arrow.right") { Text(Amount.text(details.swap.used, of: details.swap.total)) }
                    FactRow(title: "Noyau", symbol: "terminal") { Text(details.kernel) }
                    FactRow(title: "Proxmox", symbol: "shippingbox") { Text("VE \(details.proxmoxVersion)") }
                }
                if let uptime = node.load?.uptime { FactRow(title: "Allumé", symbol: "power") { Text("Depuis \(uptime.coarse)") } }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }
}
