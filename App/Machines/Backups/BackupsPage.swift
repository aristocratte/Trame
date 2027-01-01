import ProxmoxKit
import SwiftUI

/// What could bring the machine back, and how long ago it was made.
struct BackupsPage: View {
    let session: ServerSession
    let machine: Machine
    let file: MachineFile

    @State private var isBackingUp = false
    @State private var restored: MachineFile.Backup?

    var body: some View {
        ReadingView(reading: file.backups) { backups in
            let storages = session.backupStorages(for: machine)
            // More than three would leave a hole beside them.
            let areBeside = storages.count < 4
            let layout = areBeside ? AnyLayout(HStackLayout(alignment: .top, spacing: Spacing.block)) : AnyLayout(VStackLayout(spacing: Spacing.block))
            layout {
                LatestBackupBlock(session: session, machine: machine, file: file, backups: backups) { isBackingUp = true }
                    .frame(maxHeight: .infinity, alignment: .top)
                    .background(Theme.block, in: .rect(cornerRadius: Radius.block))
                StorageRooms(storages: storages)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .background(Theme.block, in: .rect(cornerRadius: Radius.block))
                    .frame(width: areBeside ? 300 : nil)
            }
            .fixedSize(horizontal: false, vertical: true)
            .sheet(isPresented: $isBackingUp) {
                NewBackupSheet(session: session, machine: machine, file: file)
            }
            .sheet(item: $restored) { backup in
                RestoreSheet(session: session, machine: machine, file: file, backup: backup)
            }
            if !backups.isEmpty {
                Block(title: "Sauvegardes", detail: "\(backups.count), soit \(Amount.text(backups.reduce(0) { $0 + $1.volume.size }))") {
                    VStack(spacing: 0) {
                        ForEach(backups) { backup in
                            BackupRow(session: session, backup: backup, machine: machine) { await file.load(machine, from: session) } restore: { restored = backup }
                        }
                    }
                }
            }
        }
    }
}
