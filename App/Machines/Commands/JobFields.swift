import ProxmoxKit
import SwiftUI

// What several jobs ask for, each on a line of its sheet.

/// How fast a copy may go. Proxmox counts in KiB a second, people in megabytes.
struct BandwidthRow: View {
    @Binding var limit: Int?

    var body: some View {
        AnswerRow(title: "Débit maximal", symbol: "gauge.with.dots.needle.33percent") {
            NumberEntry(
                title: "Débit maximal", value: Binding { limit.map { $0 / 1024 } } set: { limit = $0.map { $0 * 1024 } }, unit: "Mo/s", range: 0...1_000_000,
                prompt: "Selon le serveur"
            )
            .frame(width: 168)
        }
        .help("0 passe outre la limite du serveur")
    }
}

/// The pool a new machine goes in. Nothing shows on a server without any.
struct PoolRow: View {
    let pools: [ResourcePool]
    @Binding var selection: ResourcePool.ID?

    var body: some View {
        if !pools.isEmpty {
            AnswerRow(title: "Pool", symbol: "square.stack.3d.up") {
                PickerField(title: "Pool", selection: $selection, choices: [Choice(ResourcePool.ID?.none, "Aucun")] + pools.map { Choice(Optional($0.id), $0.id) })
                    .frame(width: 168)
            }
        }
    }
}

/// What a disk is written in, on a storage made of files.
struct FormatField: View {
    /// `nil` for the one it has already.
    var choices = DiskFormat.allCases
    @Binding var selection: DiskFormat?

    var body: some View {
        Field(title: "Format") {
            Segments(choices: choices.map { Choice(Optional($0), $0.rawValue) }, selection: $selection)
        }
        .help("qcow2 est le seul à garder des instantanés sur un stockage fait de fichiers")
    }
}

nonisolated extension Storage {
    /// What a disk that arrives there is best written in. `nil` where there is no choice.
    var bestFormat: DiskFormat? { holdsFiles ? .qcow2 : nil }
}
