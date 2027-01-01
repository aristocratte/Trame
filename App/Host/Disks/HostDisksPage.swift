import ProxmoxKit
import SwiftUI

/// The disks that are really in a host: how they are, what is on them, and what is made of them.
struct HostDisksPage: View {
    let host: Host

    @State private var desk: DisksDesk
    @State private var sheet: Sheet?

    private enum Sheet: Identifiable {
        case report(HostDisk)
        case plan([HostDisk])
        case wipe(HostDisk)
        case destroy(DiskPool)

        var id: String {
            switch self {
            case .report(let disk): "report \(disk.id)"
            case .plan: "plan"
            case .wipe(let disk): "wipe \(disk.id)"
            case .destroy(let pool): "destroy \(pool.id)"
            }
        }
    }

    init(host: Host) {
        self.host = host
        _desk = State(initialValue: DisksDesk(host.session, node: host.id))
    }

    var body: some View {
        let free = desk.disks.value?.filter(\.isFree) ?? []
        HostFrame(section: .disks, host: host, state: desk.work.map { ("\($0)…", Theme.accent) }) {
            if desk.disks.value != nil {
                Button { sheet = .plan(free) } label: { Label("Nouvel espace", systemImage: "plus") }
                    .buttonStyle(.primary)
                    .disabled(free.isEmpty || desk.work != nil)
                    .help(free.isEmpty ? "Tous les disques servent déjà" : "")
            }
        } blocks: {
            if let refusal = desk.refusal { RefusalNotice(reason: refusal) { desk.refusal = nil } }
            ReadingView(reading: desk.disks) { disks in ForEach(disks) { block($0) } }
            ReadingView(reading: desk.pools) { pools in
                Block(title: "Espaces", detail: String(pools.count)) { VStack(spacing: 2) { ForEach(pools) { row($0) } } }
            }
        }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .report(let disk): DiskReportSheet(link: host.link.disks, node: host.id, disk: disk)
            case .plan(let disks): DiskPlanSheet(desk: desk, disks: disks, taken: Set(host.snapshot.storages.map(\.name)))
            case .wipe(let disk):
                TypedNameSheet(title: "Effacer \(disk.name)", symbol: "eraser", loss: "Tout ce qu’il contient sera perdu pour de bon\u{00A0}: \(disk.contents).", name: HostDisk.shortPath(disk.path), confirmation: "Effacer le disque") {
                    desk.follow("Effacement \(disk.name.withDe)") { link, node throws(ProxmoxError) in try await link.wipe(disk.path, on: node) }
                }
            case .destroy(let pool):
                TypedNameSheet(title: "Détruire \(pool.name)", symbol: "trash", loss: "Tout ce qu’il contient sera perdu pour de bon, les disques des machines compris. Le stockage qui l’utilise disparaît aussi.", name: pool.name, confirmation: "Détruire") {
                    desk.follow("Destruction \(pool.name.withDe)") { link, node throws(ProxmoxError) in try await link.destroy(pool, on: node) }
                }
            }
        }
        .task { await desk.load() }
    }

    private func block(_ disk: HostDisk) -> some View {
        Block(title: disk.name, detail: disk.nature) {
            HStack(alignment: .top, spacing: 36) {
                VStack(alignment: .leading, spacing: 2) {
                    FactRow(title: "Santé", symbol: "heart") { StateText(text: disk.health.words.text, color: disk.health.words.color) }
                    if let life = disk.life {
                        FactRow(title: "Vie restante", symbol: "hourglass") {
                            HStack(spacing: 12) {
                                Ticks(share: life, color: life < 0.15 ? Theme.danger : Theme.good).frame(width: 120)
                                Text(Amount.percent(life))
                            }
                        }
                    }
                    FactRow(title: "Branché en", symbol: "cable.connector") { Text(HostDisk.shortPath(disk.path)) }
                }
                VStack(alignment: .leading, spacing: 2) {
                    if disk.partitions.isEmpty {
                        FactRow(title: "Contenu", symbol: "square.dashed") { Text(disk.use ?? "Vide, prêt à servir") }
                    }
                    ForEach(disk.partitions) { partition in
                        FactRow(title: HostDisk.shortPath(partition.path), symbol: "rectangle.split.3x1") { Text([partition.use ?? "Inutilisée", Amount.text(partition.size)].joined(separator: "   ")) }
                    }
                }
            }
        } actions: {
            Button("Examiner") { sheet = .report(disk) }.buttonStyle(.secondary)
            IconMenu(title: "Autres actions") {
                CommandItem(title: "Préparer (GPT)", symbol: "tablecells", obstacle: disk.isFree ? disk.hasPartitionTable ? "C’est déjà fait" : nil : "Il contient déjà quelque chose") {
                    desk.follow("Préparation \(disk.name.withDe)") { link, node throws(ProxmoxError) in try await link.prepare(disk.id, on: node) }
                }
                CommandItem(title: "Effacer…", symbol: "eraser", obstacle: disk.isInUse ? "Le serveur s’en sert" : nil) { sheet = .wipe(disk) }
            }
        }
        .disabled(desk.work != nil)
    }

    private func row(_ pool: DiskPool) -> some View {
        let storages = host.snapshot.storages.filter { $0.node == host.id && $0.name == pool.name || pool.kind == .thin(group: "pve") && $0.name == "local-lvm" }
        return ListRow(
            symbol: pool.symbol, tint: pool.isDegraded ? Theme.danger : nil, title: pool.name,
            detail: ([pool.nature, pool.state.flatMap { $0 == "ONLINE" ? nil : $0 }] + storages.map { "stockage \($0.name)" } + [pool.members.map(HostDisk.shortPath).joined(separator: ", ")]).compactMap(\.self).filter { !$0.isEmpty }.joined(separator: "   ")
        ) {
            if let usage = pool.usage {
                Ticks(share: usage.fraction, color: usage.isTight && pool.kind != .lvm ? Theme.warning : Metric.disk.color).frame(minWidth: 48, maxWidth: 160).layoutPriority(-1)
                Text(Amount.text(usage.used, of: usage.total)).font(.label).monospacedDigit().foregroundStyle(Theme.ink).fixedSize()
            }
            IconMenu(title: "Autres actions") {
                CommandItem(title: "Détruire…", symbol: "trash", obstacle: pool.holdsSystem ? "Le serveur est installé dessus" : nil) { sheet = .destroy(pool) }
            }
        }
        .disabled(desk.work != nil)
    }
}

nonisolated extension DiskPool {
    /// Proxmox installs itself in a group called `pve`, or in a pool called `rpool`.
    fileprivate var holdsSystem: Bool { kind == .lvm && name == "pve" || kind == .zfs && name == "rpool" }
}
