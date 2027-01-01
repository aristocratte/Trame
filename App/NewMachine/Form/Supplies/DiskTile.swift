import ProxmoxKit
import SwiftUI

/// The disk a new machine starts from: how large, and on which storage.
struct DiskTile: View {
    let snapshot: ClusterSnapshot
    let draft: NewMachine

    var body: some View {
        let configuration = draft.file.configuration
        let storages = snapshot.diskStorages(for: draft.machine)
        if let disk = configuration.mainDisk(in: draft.kind), !disk.isCopy, let storage = storages.first(where: { $0.name == disk.request.storage }) {
            let room = StorageRoom(storage, promised: configuration.promised(on: storage.name, besides: disk.slot))
            StockTile(metric: .disk, stock: room, part: Binding {
                // Read each time: letters can be typed faster than the page is drawn.
                draft.file.configuration.mainDisk(in: draft.kind)?.request.size ?? disk.request.size
            } set: { size in
                draft.file[.volume(of: disk.slot)] = DiskRequest(storage: disk.request.storage, size: size).volume
            }) {
                Text("sur")
                StorageName(storages: storages, selection: Binding { storage.name } set: { name in change { $0.moveMainDisk(to: name, in: draft.kind) } })
            }
        } else {
            TileFrame(metric: .disk) {
                AbsentDisk(disk: configuration.mainDisk(in: draft.kind), storage: storages.roomiest?.name) { name in
                    change { $0.mainDisk(in: draft.kind) == nil ? $0.addMainDisk(on: name, in: draft.kind) : $0.moveMainDisk(to: name, in: draft.kind) }
                }
            }
        }
    }

    private func change(_ edit: (inout Configuration) -> Void) {
        var configuration = draft.file.configuration
        edit(&configuration)
        withAnimation(Motion.state) { draft.file.take(configuration) }
    }
}

/// Why there is no size to set, and what settles it.
private struct AbsentDisk: View {
    /// One whose size is not chosen here, or whose storage does not answer.
    let disk: MainDisk?
    /// The one with the most room.
    let storage: String?
    let ask: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(reason)
                .font(.label)
                .foregroundStyle(storage == nil ? Theme.warning : Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            if let storage, disk?.isCopy != true {
                Button { ask(storage) } label: { Label(disk == nil ? "Ajouter sur \(storage)" : "Mettre sur \(storage)", systemImage: disk == nil ? "plus" : "arrow.right") }
                    .buttonStyle(.secondary)
            }
        }
        .padding(.top, 8)
    }

    private var reason: String {
        if let disk { return disk.isCopy ? "De la taille de son image, sur \(disk.request.storage)" : "\(disk.request.storage) ne répond pas" }
        return storage == nil ? "Aucun stockage de cet hôte ne prend de disque" : "Aucun disque"
    }
}

/// The storage a disk is on. It can be changed when there are others.
private struct StorageName: View {
    let storages: [Storage]
    @Binding var selection: String
    @State private var isHovered = false

    var body: some View {
        if storages.count > 1 {
            Menu {
                Picker("Stockage", selection: $selection) {
                    ForEach(storages) { storage in Text("\(storage.name)   \(Amount.text(storage.usage?.free ?? 0)) libres").tag(storage.name) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } label: {
                HStack(spacing: 5) {
                    Text(selection).font(.system(size: 12, weight: .medium)).truncationMode(.middle)
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 8, weight: .semibold))
                }
                .foregroundStyle(isHovered ? Theme.accent : Theme.ink)
                .contentShape(.rect)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
            .accessibilityLabel("Stockage du disque")
        } else {
            Text(selection).truncationMode(.middle)
        }
    }
}

extension MachineFile {
    /// Writes every option that differs.
    func take(_ wanted: Configuration) {
        let before = configuration
        for option in Set(before.options.keys).union(wanted.options.keys) where before[option] != wanted[option] { self[option] = wanted[option] }
    }
}
