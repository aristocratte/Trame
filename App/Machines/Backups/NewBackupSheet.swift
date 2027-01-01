import ProxmoxKit
import SwiftUI

struct NewBackupSheet: View {
    let session: ServerSession
    let machine: Machine
    /// Once the backup is on its way.
    let launched: () -> Void

    private let storages: [Storage]
    /// The size of the next one, judging by the last. `nil` when nothing tells.
    private let expectedSize: Int64?
    @State private var options: BackupOptions

    init(session: ServerSession, machine: Machine, file: MachineFile, launched: @escaping () -> Void = {}) {
        (self.session, self.machine, self.launched) = (session, machine, launched)
        let (storages, last) = (session.backupStorages(for: machine), file.backups.value?.first)
        (self.storages, expectedSize) = (storages, last?.volume.size)
        // Where the last one went, or where there is the most room.
        let usual = storages.first { $0.id == last?.storage.id } ?? storages.max { ($0.usage?.free ?? 0) < ($1.usage?.free ?? 0) }
        // Its name in the notes tells what the backup was, long after the machine is gone.
        _options = State(initialValue: BackupOptions(storage: usual?.name ?? "", notes: machine.name))
    }

    var body: some View {
        SheetFrame(title: "Sauvegarder \(machine.name)", symbol: "archivebox", confirmation: "Sauvegarder", isReady: !storages.isEmpty, width: 620) {
            var options = options
            options.notes = options.notes.trimmingCharacters(in: .whitespacesAndNewlines)
            Task { await session.launch(.backUp(options), on: machine) }
            launched()
        } content: {
            Field(title: "Stockage") {
                StorageCards(storages: storages, added: expectedSize, selection: $options.storage)
                if let obstacle { Explanation(text: obstacle) }
            }
            // A machine that is off has nothing to interrupt.
            if machine.load != nil {
                Field(title: "Pendant la copie, la machine") {
                    HStack(spacing: 10) {
                        ForEach(BackupOptions.Mode.allCases, id: \.self) { mode in
                            ChoiceCard(title: mode.title, isSelected: options.mode == mode) { options.mode = mode } picture: {
                                BackupModePicture(mode: mode, kind: machine.kind)
                            }
                            .help(mode.help(for: machine.kind))
                        }
                    }
                }
            }
            Field(title: "Notes") {
                ParagraphEntry(title: "Notes", text: $options.notes, lines: 1...4)
            }
            VStack(spacing: 0) {
                AnswerRow(title: "Empêcher la suppression", symbol: "lock") { Switch(title: "Empêcher la suppression", isOn: $options.isProtected) }
                AnswerRow(title: "Compression", symbol: "arrow.down.right.and.arrow.up.left") {
                    Segments(choices: BackupOptions.Compression.allCases.map { Choice($0, $0.title) }, selection: $options.compression)
                }
            }
        }
    }

    private var obstacle: String? {
        if storages.isEmpty { return "Aucun stockage \(machine.node.withDe) n’accepte de sauvegardes." }
        guard let expectedSize, let usage = storages.first(where: { $0.name == options.storage })?.usage, usage.free < expectedSize else { return nil }
        return "La dernière sauvegarde faisait \(Amount.text(expectedSize))\u{00A0}: il n’y a plus assez de place ici."
    }
}

extension BackupOptions.Compression {
    var title: String {
        switch self {
        case .zstd: "Zstandard"
        case .lzo: "LZO"
        case .gzip: "Gzip"
        case .none: "Aucune"
        }
    }
}
