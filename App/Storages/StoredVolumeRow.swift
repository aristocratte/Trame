import ProxmoxKit
import SwiftUI

/// Anything on a storage but a backup, and what can be done with it.
struct StoredVolumeRow: View {
    let session: ServerSession
    let snapshot: ClusterSnapshot
    let storage: Storage
    let volume: Volume
    let reload: () async -> Void

    @Environment(Navigator.self) private var navigator

    var body: some View {
        ListRow(symbol: VolumeFamily(volume.kind).symbol, title: volume.name, detail: detail) {
            if let machine {
                Button { navigator.open(.machine(machine.id), tab: .hardware) } label: { Label(machine.name, systemImage: machine.symbol) }.buttonStyle(.quiet)
            }
            if volume.kind == .installer || volume.kind == .containerTemplate {
                Button("Créer une machine") {
                    session.workshop.prepare(from: volume, on: storage.node)
                    navigator.openNewMachine()
                }
                .buttonStyle(.secondary)
            }
            // A disk goes with its machine, unless the machine is gone.
            if machine == nil { DeleteVolumeButton(session: session, volume: volume, storage: storage) { Task { await reload() } } }
        }
        if case .failed(let reason) = session.deletions[volume.id] { Explanation(text: reason).padding(.bottom, 8) }
    }

    private var isDisk: Bool { VolumeFamily(volume.kind) == .disks }
    private var machine: Machine? { isDisk ? volume.machine.flatMap(snapshot.machine) : nil }

    private var detail: String {
        [Amount.text(volume.size), volume.createdAt?.precise, isDisk && machine == nil ? "Plus aucune machine ne s’en sert" : nil].compactMap(\.self).joined(separator: "   ")
    }
}

/// A file of this Mac on its way.
struct UploadRow: View {
    let uploads: Uploads
    let upload: Uploads.Upload

    var body: some View {
        ListRow(symbol: "arrow.up.circle", title: upload.name, detail: "\(Amount.text(Int64(Double(upload.size) * upload.progress), of: upload.size))") {
            Ticks(share: upload.progress, color: Theme.accent, height: 12).frame(width: 120)
            Text(Amount.percent(upload.progress)).font(.text).monospacedDigit().foregroundStyle(Theme.ink).frame(width: 48, alignment: .trailing)
            IconButton(symbol: "xmark", title: upload.failure == nil ? "Arrêter l’envoi" : "Retirer") { uploads.stop(upload) }
        }
        if let failure = upload.failure { Explanation(text: failure).padding(.bottom, 8) }
    }
}
