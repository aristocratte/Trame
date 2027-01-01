import ProxmoxKit
import SwiftUI

/// A disk of a virtual machine: a new one, the options of one that is there, or one to plug back.
struct DiskSheet: View {
    enum Purpose: Hashable {
        case new
        /// What is there already, or has been asked for here.
        case change(Disk.ID)
        case plugBack(Disk.ID)
    }

    let session: ServerSession
    let snapshot: ClusterSnapshot
    let machine: Machine
    let file: MachineFile
    let purpose: Purpose

    private let slots: DriveSlots
    @State private var draft: PartDraft
    /// The image a new disk starts as a copy of, empty until it is chosen. `nil` for an empty disk.
    @State private var copy: Volume.ID?

    init(session: ServerSession, snapshot: ClusterSnapshot, machine: Machine, file: MachineFile, purpose: Purpose) {
        (self.session, self.snapshot, self.machine, self.file, self.purpose) = (session, snapshot, machine, file, purpose)
        var taken = file.inventory.everything
        if case .change(let slot) = purpose { taken[slot] = nil }
        slots = DriveSlots(taken: taken)

        var draft = PartDraft(slot: slots.forDisk ?? "scsi0")
        switch purpose {
        case .new:
            let storages = snapshot.diskStorages(for: machine)
            // With the disks that are there already, or where there is the most room.
            let usual = taken.disks.lazy.compactMap(\.storage).first { name in storages.contains { $0.name == name } }
            let storage = usual ?? storages.max { $0.freeSpace < $1.freeSpace }?.name ?? ""
            draft[.volume(of: draft.slot)] = DiskRequest(storage: storage, size: 32).volume
            draft[.hasOwnThread(draft.slot)] = DiskBus(slot: draft.slot)?.canHaveOwnThread(with: taken[.diskController]) == true
        case .change(let slot):
            draft = PartDraft(slot: slot, in: file.configuration)
        case .plugBack(let slot):
            draft[.volume(of: draft.slot)] = file.configuration.disk(slot)?.volume ?? ""
        }
        _draft = State(initialValue: draft)
        let image = draft[.importedImage(of: draft.slot)]
        _copy = State(initialValue: image.isEmpty ? nil : image)
    }

    var body: some View {
        SheetFrame(title: title, symbol: "internaldrive", confirmation: confirmation, isReady: isReady, width: 600) {
            draft[.importedImage(of: draft.slot)] = copy ?? ""
            if case .change(let old) = purpose { file.plug(draft, inPlaceOf: old) } else { file.plug(draft) }
        } content: {
            form
        }
        .environment(nil as MachineFile?)
    }

    @ViewBuilder private var form: some View {
        if let request {
            if !images.isEmpty { source }
            Field(title: "Stockage") {
                StorageCards(storages: snapshot.diskStorages(for: machine), added: copy == nil ? request.bytes : nil, selection: Binding { request.storage } set: { storage in
                    ask { $0.storage = storage }
                })
            }
            if copy == nil {
                Field(title: "Taille") {
                    DiskSizeField(size: Binding { request.size } set: { size in ask { $0.size = size } }, scale: SizeScale(current: 0, free: storage?.freeSpace ?? 0), storage: request.storage)
                }
            }
        }
        if canChooseSlot {
            Field(title: "Emplacement") { SlotField(slots: slots, slot: Binding { draft.slot } set: { draft.plug(into: $0) }) }
        }
        let offersFormat = request != nil && storage?.holdsFiles == true
        if case .change = purpose {
            DiskOptions(draft: $draft, controller: file[.diskController])
            AdvancedFold { FineDiskOptions(draft: $draft, offersFormat: offersFormat) }
        } else {
            // First of all a disk has a size and a place. Its options are good as they are.
            AdvancedFold {
                DiskOptions(draft: $draft, controller: file[.diskController])
                FineDiskOptions(draft: $draft, offersFormat: offersFormat)
            }
        }
    }

    /// Something to copy, for those who have images of disks on a storage.
    @ViewBuilder private var source: some View {
        Field(title: "Contenu") {
            VStack(alignment: .leading, spacing: 10) {
                Segments(choices: [Choice(false, "Vide"), Choice(true, "Copie d’une image")], selection: Binding { copy != nil } set: { copies in
                    copy = copies ? "" : nil
                    ask { $0.size = copies ? 0 : 32 }
                })
                if copy != nil {
                    VolumeChoices(
                        session: session, storages: images, kind: .diskImage, absence: "Aucune image de disque sur ces stockages",
                        selection: Binding { copy ?? "" } set: { copy = $0 }
                    )
                }
            }
        }
    }

    private var images: [Storage] { snapshot.storages(within: machine, for: .diskImage) }
    private var request: DiskRequest? { DiskRequest(volume: draft[.volume(of: draft.slot)]) }
    private var storage: Storage? { snapshot.diskStorages(for: machine).first { $0.name == request?.storage } }

    private func ask(_ change: (inout DiskRequest) -> Void) {
        guard var request else { return }
        change(&request)
        draft[.volume(of: draft.slot)] = request.volume
    }

    private var isReady: Bool {
        guard FineDiskOptions.isAcceptable(draft), copy != "" else { return false }
        return request == nil || storage != nil
    }

    /// A disk in use has to be unplugged first: a running machine could end up with it in two slots at once.
    private var canChooseSlot: Bool {
        if case .change(let slot) = purpose { file.inventory.presence(of: slot) == .planned } else { true }
    }

    private var title: String {
        switch purpose {
        case .new: "Nouveau disque"
        case .change(let slot): "Options de \(slot)"
        case .plugBack: "Rebrancher \(draft[.volume(of: draft.slot)].fileName)"
        }
    }

    private var confirmation: String {
        switch purpose {
        case .new: "Ajouter"
        case .change: "Valider"
        case .plugBack: "Rebrancher"
        }
    }
}

extension Volume.Kind {
    /// The image of a disk, made by another system or offered for download.
    nonisolated static let diskImage = Volume.Kind.other("import")
}

extension Storage {
    /// A folder rather than a pool of volumes: disks on it are files, of one format or another.
    nonisolated var holdsFiles: Bool { !accepts.isDisjoint(with: [.installer, .backup, .containerTemplate, .snippet, .diskImage]) }
}
