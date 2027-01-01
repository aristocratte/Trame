import ProxmoxKit
import SwiftUI

extension ClusterSnapshot {
    /// The storages a machine can reach that take something of this kind.
    func storages(within reach: Machine, for kind: Volume.Kind) -> [Storage] {
        storages.filter { $0.accepts.contains(kind) && $0.usage != nil && ($0.isShared || $0.node == reach.node) }
    }

    /// Those that take its disks.
    func diskStorages(for machine: Machine) -> [Storage] {
        storages(within: machine, for: machine.kind == .container ? .containerDisk : .virtualMachineDisk)
    }
}

/// Where something goes: a card for each storage, with how full it is.
struct StorageCards: View {
    let storages: [Storage]
    /// The size of what is about to be put there, in bytes. `nil` when nothing tells.
    var added: Int64?
    /// By name, as Proxmox writes it.
    @Binding var selection: String

    var body: some View {
        if storages.isEmpty {
            EmptyLine(symbol: "internaldrive", text: "Aucun stockage n’accepte cela ici")
        } else {
            ChoiceGrid(minimum: 160) {
                ForEach(storages) { storage in
                    StorageCard(storage: storage, added: added, isSelected: selection == storage.name) { selection = storage.name }
                }
            }
        }
    }
}

struct StorageCard: View {
    let storage: Storage
    var added: Int64?
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        ChoiceCard(title: storage.name, detail: storage.usage.map { "\(Amount.text($0.free)) libres" }, isSelected: isSelected, select: select) {
            if let usage = storage.usage {
                StorageGauge(usage: usage, added: isSelected ? added : nil, height: 30).padding(.horizontal, 14)
            }
        }
    }
}

/// What is taken on a storage, and what is about to be.
struct StorageGauge: View {
    let usage: Usage
    /// `nil` when nothing is added, or nothing tells how much.
    var added: Int64?
    var height = 10.0

    var body: some View {
        StrokeStrip { index, count in
            let used = Int((usage.fraction * Double(count)).rounded())
            // Something is always more than nothing.
            let coming = added.map { max(1, Int((Double($0) / Double(max(1, usage.total)) * Double(count)).rounded())) } ?? 0
            return index < used ? Metric.disk.color : index < used + coming ? Theme.accent : Theme.track
        }
        .frame(height: height)
    }
}
