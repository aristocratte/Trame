import ProxmoxKit
import SwiftUI

/// A device of the server that shows up in the `/dev` of a container, and who can use it there.
struct NodeDeviceSheet: View {
    let file: MachineFile
    let isNew: Bool

    @State private var draft: PartDraft
    @State private var path: String
    @State private var mode: AccessMode

    init(file: MachineFile, draft: PartDraft, isNew: Bool) {
        (self.file, self.isNew) = (file, isNew)
        _draft = State(initialValue: draft)
        _path = State(initialValue: draft[.devicePath(of: draft.slot)])
        _mode = State(initialValue: AccessMode(draft[.deviceMode(of: draft.slot)]) ?? .usual)
    }

    var body: some View {
        SheetFrame(title: DeviceKind.node.title, symbol: DeviceKind.node.symbol, confirmation: isNew ? "Ajouter" : "Valider", isReady: check == .valid) {
            let slot = draft.slot
            draft[.devicePath(of: slot)] = path
            draft[.deviceMode(of: slot)] = mode == .usual ? "" : mode.text
            file.plug(draft)
        } content: {
            Field(title: "Chemin") { CheckedEntry(title: "Chemin", text: $path, prompt: "/dev/dri/renderD128", check: check) }
            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 8) {
                GridRow {
                    Text("Dans le conteneur").font(.label)
                    Text("Numéro").font(.small)
                    Text("Droits").font(.small)
                }
                .foregroundStyle(Theme.secondary)
                holder("Propriétaire", number: $draft.setting { .deviceUser(of: $0) }, right: $mode.owner)
                holder("Groupe", number: $draft.setting { .deviceGroup(of: $0) }, right: $mode.group)
                holder("Les autres", number: nil, right: $mode.others)
            }
            SwitchRow(OptionEntry(.deniesWriting(draft.slot), "Lecture seule", "pencil.slash"), isOn: $draft.setting { .deniesWriting($0) })
                .help("Deny write\u{00A0}: personne ne peut y écrire depuis le conteneur, quels que soient les droits.")
        }
        .environment(nil as MachineFile?)
    }

    private func holder(_ title: String, number: Binding<Int?>?, right: Binding<Int>) -> some View {
        GridRow {
            Text(title)
                .font(.label)
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let number {
                NumberEntry(title: "Numéro, \(title.lowercased())", value: number, prompt: "0").frame(width: 100)
            } else {
                Color.clear.frame(width: 100, height: 30)
            }
            PickerField(title: "Droits, \(title.lowercased())", selection: right, choices: [0, 4, 2, 6].map { Choice($0, AccessMode.title(of: $0)) })
                .frame(width: 160)
        }
    }

    private var check: TypingCheck {
        let other = file.inventory.everything.devices(in: .container).first { $0.id != draft.slot && file.inventory.everything[.devicePath(of: $0.id)] == path }
        return other.map { .wrong("Déjà donné par \($0.id)") } ?? .path(path, startingWith: "/dev/")
    }
}
