import ProxmoxKit
import SwiftUI

/// A folder of the server that a virtual machine can mount, by the name it has for the whole cluster.
struct SharedFolderSheet: View {
    let session: ServerSession
    let machine: Machine
    let file: MachineFile
    let isNew: Bool

    @State private var draft: PartDraft
    @State private var name: String

    init(session: ServerSession, machine: Machine, file: MachineFile, draft: PartDraft, isNew: Bool) {
        (self.session, self.machine, self.file, self.isNew) = (session, machine, file, isNew)
        _draft = State(initialValue: draft)
        _name = State(initialValue: draft[.sharedFolder(of: draft.slot)])
    }

    var body: some View {
        SheetFrame(title: DeviceKind.sharedFolder.title, symbol: DeviceKind.sharedFolder.symbol, confirmation: isNew ? "Ajouter" : "Valider", isReady: TypingCheck.mappingName(name) == .valid) {
            draft[.sharedFolder(of: draft.slot)] = name
            file.plug(draft)
        } content: {
            form
        }
        .environment(nil as MachineFile?)
    }

    @ViewBuilder private var form: some View {
        let slot = draft.slot
        let folders = session.offers[machine.node]?.sharedFolders ?? []
        if folders.isEmpty {
            Field(title: "Nom") {
                CheckedEntry(title: "Nom", text: $name, prompt: "media", check: .mappingName(name))
                    .help("Celui donné au dossier dans Centre de données, Correspondances.")
            }
        } else {
            VStack(spacing: 6) {
                ForEach(folders, id: \.self) { folder in ChoiceLine(title: folder, isSelected: folder == name) { name = folder } }
            }
        }
        Field(title: "Cache dans la machine") {
            Segments(choices: [Choice("auto", "Automatique"), Choice("always", "Toujours"), Choice("metadata", "Noms et tailles"), Choice("never", "Jamais")], selection: $draft.setting { .sharedFolderCache(of: $0) })
                .help("auto, always, metadata, never")
        }
        OptionGrid(minimum: 230) {
            SwitchRow(OptionEntry(.exposesAccessLists(slot), "Droits étendus", "person.2"), isOn: $draft.setting { .exposesAccessLists($0) })
                .help("ACL POSIX")
            // The first cannot do without the second.
            SwitchRow(OptionEntry(.exposesAttributes(slot), "Attributs étendus", "tag"), isOn: Binding { draft[.exposesAttributes(slot)] || draft[.exposesAccessLists(slot)] } set: { draft[.exposesAttributes(slot)] = $0 })
                .disabled(draft[.exposesAccessLists(slot)])
                .help("xattr")
            SwitchRow(OptionEntry(.bypassesCache(slot), "Accès direct", "arrow.right.to.line"), isOn: $draft.setting { .bypassesCache($0) })
                .help("Direct IO\u{00A0}: respecte les programmes qui demandent à se passer du cache.")
        }
    }
}
