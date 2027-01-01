import ProxmoxKit
import SwiftUI

struct DeleteVolumeButton: View {
    let session: ServerSession
    let volume: Volume
    let storage: Storage
    let whenDeleted: () -> Void

    var body: some View {
        ConfirmButton(question: "Supprimer \(volume.name) ?", consequence: "\(Amount.text(volume.size)) effacés pour de bon.", confirmation: "Supprimer") {
            Task { if await session.delete(volume, from: storage) { whenDeleted() } }
        } label: {
            Text(session.deletions[volume.id] == .running ? "Suppression…" : "Supprimer")
        }
        .buttonStyle(.quiet)
        .disabled(volume.isProtected || session.deletions[volume.id] == .running)
        .help(volume.isProtected ? "Protégé dans Proxmox" : "")
    }
}
