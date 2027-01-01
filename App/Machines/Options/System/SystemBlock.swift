import ProxmoxKit
import SwiftUI

/// What runs inside a virtual machine, and how Proxmox talks to it.
struct SystemBlock: View, OptionHolder {
    let session: ServerSession
    let file: MachineFile

    private static let system = OptionEntry(.system, "Système", "macwindow", keywords: "ostype os type linux windows solaris système d’exploitation")
    private static let version = OptionEntry(.system, "Version", "number")
    private static let kernel = OptionEntry(.system, "Noyau", "number")
    private static let name = OptionEntry(.name(of: .virtualMachine), "Nom", "character.cursor.ibeam", keywords: "name renommer rename")
    private static let agent = OptionEntry(.usesGuestAgent, "Agent invité", "bubble.left.and.text.bubble.right", keywords: "qemu guest agent qga")
    private static let trim = OptionEntry(.trimsClonedDisks, "Libérer l’espace après une copie", "scissors", keywords: "agent fstrim_cloned_disks trim discard clone")
    private static let freeze = OptionEntry(.freezesForBackup, "Figer les disques à la sauvegarde", "snowflake", keywords: "agent freeze-fs-on-backup fsfreeze backup")
    private static let clock = OptionEntry(.setsClockOnResume, "Remettre à l’heure après une pause", "clock.badge.checkmark", keywords: "agent sync-time-on-resume heure")
    private static let channel = OptionEntry(.guestAgentChannel, "Liaison avec l’agent", "cable.connector", keywords: "agent type virtio isa série")

    private static let agentOptions = [trim, freeze, channel]

    static func entries(for kind: Machine.Kind) -> [OptionEntry] {
        kind == .virtualMachine ? [system, name, agent] + agentOptions : []
    }

    var body: some View {
        let family = SystemFamily(of: file[.system])
        Block(title: Self.system.title) {
            VStack(alignment: .leading, spacing: 12) {
                EvenRows { ForEach(SystemFamily.allCases, id: \.self) { card($0, isChosen: $0 == family) } }
                    .found(as: Self.system)
                OptionGrid {
                    GuardedRow(Self.name, .name(of: .virtualMachine), in: file, rule: .hostName)
                    if family.versions.count > 1 {
                        PickerRow(family == .linux ? Self.kernel : Self.version, selection: file.binding(.system), choices: family.versions)
                    }
                    SwitchRow(Self.agent, isOn: animated(.usesGuestAgent))
                        .help("Un petit programme dans la machine : il donne ses adresses, l’éteint proprement et prépare ses sauvegardes.")
                        .standsIn(for: file[.usesGuestAgent] ? [] : Self.agentOptions)
                    if file[.usesGuestAgent] { agentRows }
                }
            }
        } actions: {
            TitleMark(Self.system)
        }
    }

    @ViewBuilder private var agentRows: some View {
        SwitchRow(Self.freeze, isOn: file.binding(.freezesForBackup))
            .help("La copie est alors cohérente, même prise en marche.")
        SwitchRow(Self.trim, isOn: file.binding(.trimsClonedDisks))
            .help("Rend au stockage ce qui est vide, après le déplacement d’un disque ou une migration.")
        if session.version.isAtLeast("9.3") { SwitchRow(Self.clock, isOn: file.binding(.setsClockOnResume)) }
        OptionRow(Self.channel) {
            Segments(choices: [Choice("virtio", "VirtIO"), Choice("isa", "ISA")], selection: file.binding(.guestAgentChannel))
        }
        .help("ISA pour un système sans pilote VirtIO.")
    }

    private func animated(_ setting: Setting<Bool>) -> Binding<Bool> {
        Binding { file[setting] } set: { isOn in withAnimation(Motion.layout) { file[setting] = isOn } }
    }

    private func card(_ family: SystemFamily, isChosen: Bool) -> some View {
        ChoiceCard(title: family.title, isSelected: isChosen) {
            guard !isChosen else { return }
            // Back to the version it had, when it is one of these.
            let kept = file.kept[.system]
            withAnimation(Motion.layout) { file[.system] = SystemFamily(of: kept) == family ? kept : family.versions.first?.value ?? "other" }
        } picture: {
            SystemPicture(family: family, isChosen: isChosen)
        }
    }
}
