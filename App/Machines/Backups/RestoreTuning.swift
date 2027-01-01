import ProxmoxKit
import SwiftUI

/// What can be changed on the way from a backup to a machine. Whatever is left empty is as in the backup.
struct RestoreTuning: View {
    @Binding var changes: RestoreChanges
    let kind: Machine.Kind
    /// The settings in the backup, shown in the fields that are empty.
    let held: Configuration?
    /// Whether it can start before all of it is there.
    let isLive: Bool
    /// Those a new machine can go in.
    var pools: [ResourcePool] = []

    var body: some View {
        VStack(spacing: 0) {
            number("Cœurs", Metric.processor.symbol, $changes.cores, upTo: 8192, held: held?[.cores] ?? (kind == .virtualMachine ? 1 : nil))
            if kind == .virtualMachine { number("Sockets", "square.grid.2x2", $changes.sockets, upTo: 4, held: held?[.sockets]) }
            AnswerRow(title: "Mémoire", symbol: Metric.memory.symbol) {
                NumberEntry(
                    title: "Mémoire", value: Binding { changes.memory.map { Double($0) / 1_073_741_824 } } set: { changes.memory = $0.map { Int64(($0 * 1024).rounded()) << 20 } },
                    unit: "Go", range: 0.016...8192, prompt: held.map { Amount.text($0[.memory]) } ?? ""
                )
                .frame(width: Self.width)
            }
            if kind == .container {
                AnswerRow(title: "Conteneur privilégié", symbol: "lock.shield") {
                    Segments(choices: [Choice(Bool?.none, "Comme avant"), Choice(true, "Non"), Choice(false, "Oui")], selection: $changes.isUnprivileged)
                }
            }
            BandwidthRow(limit: $changes.bandwidth)
            PoolRow(pools: pools, selection: $changes.pool)
            if isLive {
                AnswerRow(title: "Démarrer pendant la copie", symbol: "bolt") {
                    Switch(title: "Démarrer pendant la copie", isOn: $changes.startsMeanwhile)
                }
                .help("Live restore\u{00A0}: elle lit dans la sauvegarde ce qui n’est pas encore copié. Si la copie échoue, ce qu’elle a écrit entre-temps est perdu.")
            }
        }
    }

    private static let width = 168.0

    private func number(_ title: String, _ symbol: String, _ value: Binding<Int?>, upTo limit: Int, held: Int?) -> some View {
        AnswerRow(title: title, symbol: symbol) {
            NumberEntry(title: title, value: value, range: 1...limit, prompt: held.map(String.init) ?? "").frame(width: Self.width)
        }
    }
}

/// The disks a backup gives back, and where they can go.
nonisolated struct RestoredDisks {
    /// Those that take them, on the host of the machine.
    let storages: [Storage]
    /// Where they were.
    let origins: Set<String>
    let size: Int64

    /// - Parameter held: the settings in the backup, `nil` as long as nobody knows them.
    init(_ held: Configuration?, on storages: [Storage]) {
        let disks = held?.carriedVolumes.filter { $0.use != .unused } ?? []
        (self.storages, origins, size) = (storages, Set(disks.compactMap(\.storage)), disks.compactMap(\.size).reduce(0, +))
    }

    /// Where one of them was is not there any more: they have to go somewhere else.
    var areHomeless: Bool { !origins.isSubset(of: storages.map(\.name)) }

    var hasChoice: Bool { !origins.isEmpty && (storages.count > 1 || areHomeless) }

    var roomiest: Storage? { storages.max { ($0.usage?.free ?? 0) < ($1.usage?.free ?? 0) } }
}

extension MachineJob {
    /// Nothing is said of what is as in the backup.
    nonisolated static func restoring(_ backup: Volume.ID, to target: RestoreTarget, with changes: RestoreChanges) -> MachineJob {
        changes.isEmpty ? .restoreBackup(backup, to: target) : .restoreChanged(backup, to: target, changes)
    }

    /// The backup that is taking the place of its machine.
    nonisolated var backupComingBack: Volume.ID? {
        switch self {
        case .restoreBackup(let backup, to: .sameMachine), .restoreChanged(let backup, to: .sameMachine, _): backup
        default: nil
        }
    }
}
