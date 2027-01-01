import ProxmoxKit
import SwiftUI

/// A backup, and what can be done with it.
struct BackupRow: View {
    let session: ServerSession
    let backup: MachineFile.Backup
    /// The one it was made from. `nil` when it is gone.
    let machine: Machine?
    /// Whose it is, among those of several machines.
    var owner: String?
    /// Reads them again, once something about them has changed.
    let reload: () async -> Void
    /// `nil` for a file nobody knows how to restore.
    let restore: (() -> Void)?

    @State private var isEditing = false
    @State private var isReading = false
    @State private var isDeleting = false
    /// What was just asked for, until the server says so too.
    @State private var protection: Bool?
    @State private var refusal: String?

    private var volume: Volume { backup.volume }
    private var isProtected: Bool { protection ?? volume.isProtected }
    private var isLeaving: Bool { session.deletions[volume.id] == .running }
    private var isComingBack: Bool {
        guard let job = machine.flatMap({ session.jobs[$0.id] }) else { return false }
        return job.isRunning && job.action.backupComingBack == volume.id
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                IconTile(symbol: "archivebox", tint: isLeaving || isComingBack ? Theme.accent : nil)
                VStack(alignment: .leading, spacing: 3) {
                    Text(owner ?? volume.createdAt?.precise ?? volume.name)
                        .font(.label)
                        .foregroundStyle(Theme.ink)
                    Group {
                        if isLeaving {
                            Text("Suppression en cours").foregroundStyle(Theme.accent)
                        } else if isComingBack {
                            Text("Restauration en cours").foregroundStyle(Theme.accent)
                        } else {
                            Text((owner == nil ? [volume.createdAt?.ago, Amount.text(volume.size), backup.storage.name] : [volume.createdAt?.precise, Amount.text(volume.size)]).compactMap(\.self).joined(separator: "   "))
                                .foregroundStyle(Theme.secondary)
                        }
                    }
                    .font(.small)
                    EditableNotes(notes: volume.notes == machine?.name ? nil : notes, isEditing: $isEditing) { () throws(ProxmoxError) in
                        try await session.link.notes(on: volume.id, of: backup.storage)
                    } save: { notes throws(ProxmoxError) in
                        try await session.link.write(notes: notes, on: volume.id, of: backup.storage)
                        await reload()
                    }
                    .padding(.top, 3)
                }
                .monospacedDigit()
                .textSelection(.enabled)
                Spacer(minLength: 12)
                HStack(spacing: 20) {
                    HStack(spacing: 8) {
                        Image(systemName: isProtected ? "lock.fill" : "lock.open")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(isProtected ? Theme.ink : Theme.muted)
                            .contentTransition(.symbolEffect(.replace))
                            .frame(width: 16)
                        Switch(title: "Empêcher la suppression", isOn: Binding { isProtected } set: { wanted in Task { await protect(wanted) } })
                    }
                    .help("Empêche Proxmox de supprimer cette sauvegarde, même quand il fait de la place")
                    HStack(spacing: 8) {
                        // Another machine can be made of it whatever this one is doing.
                        if let restore { Button("Restaurer", action: restore).buttonStyle(.secondary) }
                        IconMenu(title: "Autres actions") {
                            Button("Lire la configuration", systemImage: "doc.text") { isReading = true }
                            Button(notes == nil ? "Ajouter des notes" : "Modifier les notes", systemImage: "pencil") {
                                withAnimation(Motion.layout) { isEditing = true }
                            }
                            Divider()
                            Button(isProtected ? "Supprimer (protégée)" : "Supprimer", systemImage: "trash", role: .destructive) { isDeleting = true }
                                .disabled(isProtected)
                        }
                        .popover(isPresented: $isDeleting, arrowEdge: .bottom) {
                            Confirmation(
                                question: "Supprimer cette sauvegarde\u{00A0}?",
                                consequence: "\(Amount.text(volume.size)) effacés pour de bon sur \(backup.storage.name).",
                                confirmation: "Supprimer"
                            ) {
                                Task { if await session.delete(volume, from: backup.storage) { await reload() } }
                            }
                        }
                    }
                }
            }
            .disabled(isLeaving)
            if let refusal = refusal ?? deletionFailure { Explanation(text: refusal).padding(.leading, 44) }
        }
        .padding(.vertical, 10)
        .sheet(isPresented: $isReading) { HeldConfigurationSheet(session: session, backup: backup) }
    }

    /// Their first line.
    private var notes: String? {
        volume.notes.flatMap { $0.isEmpty ? nil : $0 }
    }

    private var deletionFailure: String? {
        if case .failed(let reason) = session.deletions[volume.id] { reason } else { nil }
    }

    private func protect(_ wanted: Bool) async {
        protection = wanted
        do {
            try await session.link.protect(volume.id, wanted, on: backup.storage)
            refusal = nil
            await reload()
        } catch {
            refusal = error.explanation
        }
        protection = nil
    }
}
