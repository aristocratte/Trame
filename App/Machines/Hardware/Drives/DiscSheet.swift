import ProxmoxKit
import SwiftUI

/// What is in a CD/DVD drive, whether it is there already or new.
struct DiscSheet: View {
    let session: ServerSession
    let snapshot: ClusterSnapshot
    let machine: Machine
    let file: MachineFile
    /// `nil` for a new drive.
    let slot: Disk.ID?

    private nonisolated enum Source: Hashable { case image, serverDrive, nothing }

    private let slots: DriveSlots
    @State private var draft: PartDraft
    @State private var source: Source
    @State private var image: Volume.ID

    init(session: ServerSession, snapshot: ClusterSnapshot, machine: Machine, file: MachineFile, slot: Disk.ID?) {
        (self.session, self.snapshot, self.machine, self.file, self.slot) = (session, snapshot, machine, file, slot)
        var taken = file.inventory.everything
        if let slot { taken[slot] = nil }
        slots = DriveSlots(taken: taken)
        let draft = slot.map { PartDraft(slot: $0, in: file.configuration) } ?? PartDraft(slot: slots.forDisc ?? "ide2", text: "none,media=cdrom")
        let volume = draft[.volume(of: draft.slot)]
        _draft = State(initialValue: draft)
        // Whoever opens an empty drive has something to put in it.
        _source = State(initialValue: volume == "cdrom" ? .serverDrive : .image)
        _image = State(initialValue: volume.contains(":") ? volume : "")
    }

    var body: some View {
        SheetFrame(title: slot == nil ? "Nouveau lecteur CD/DVD" : "Lecteur CD/DVD", symbol: "opticaldisc", confirmation: slot == nil ? "Ajouter" : "Valider", isReady: source != .image || !image.isEmpty) {
            file.plug(draft.holding(source == .image ? image : source == .serverDrive ? "cdrom" : "none"))
        } content: {
            Segments(choices: [Choice(.image, "Image ISO"), Choice(.serverDrive, "Lecteur du serveur"), Choice(.nothing, "Vide")], selection: $source)
            if source == .image {
                VolumeChoices(session: session, storages: snapshot.storages(within: machine, for: .installer), kind: .installer, absence: "Aucune image ISO sur ces stockages", selection: $image)
            }
            if slot == nil {
                Field(title: "Emplacement") {
                    SlotField(slots: slots, slot: Binding { draft.slot } set: { draft.plug(into: $0) }, buses: DriveSlots.busesForDiscs)
                }
            }
        }
        .environment(nil as MachineFile?)
    }
}

extension PartDraft {
    /// A drive with another disc in it. The size written there is that of the one before.
    nonisolated func holding(_ volume: String) -> PartDraft {
        var drive = self
        if drive[.volume(of: slot)] != volume {
            var fields = Fields(text ?? "")
            fields["size"] = nil
            drive.text = fields.text
            drive[.volume(of: slot)] = volume
        }
        return drive
    }
}
