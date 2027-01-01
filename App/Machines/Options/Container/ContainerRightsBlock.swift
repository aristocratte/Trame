import ProxmoxKit
import SwiftUI

/// What a container may do that is usually left to the host.
struct ContainerRightsBlock: View, OptionHolder {
    let file: MachineFile

    private static let privilege = OptionEntry(.isUnprivileged, "Conteneur privilégié", "lock.shield", keywords: "unprivileged privileged root sans privilège")
    private static let nesting = OptionEntry(.allowsNesting, "Conteneurs imbriqués", "square.on.square.dashed", keywords: "features nesting docker lxc systemd")
    private static let keyctl = OptionEntry(.allowsKeyctl, "Trousseau du noyau", "key", keywords: "features keyctl docker")
    private static let fuse = OptionEntry(.allowsFUSE, "Systèmes de fichiers FUSE", "puzzlepiece.extension", keywords: "features fuse sshfs rclone appimage")
    private static let nodes = OptionEntry(.allowsDeviceNodes, "Création de périphériques", "externaldrive.badge.plus", keywords: "features mknod device nodes")
    private static let mounts = OptionEntry(.mountableSystems, "Montages réseau", "externaldrive.connected.to.line.below", keywords: "features mount nfs cifs smb samba partage")

    static func entries(for kind: Machine.Kind) -> [OptionEntry] {
        kind == .container ? [nesting, keyctl, fuse, nodes, mounts, privilege] : []
    }

    var body: some View {
        let isUnprivileged = file[.isUnprivileged]
        Block(title: "Droits") {
            OptionGrid {
                SwitchRow(Self.nesting, isOn: file.binding(.allowsNesting))
                    .help("Nesting : pour Docker, et pour les systèmes récents qui isolent leurs services.")
                OptionRow(Self.keyctl) {
                    if isUnprivileged {
                        Switch(title: Self.keyctl.title, isOn: file.binding(.allowsKeyctl))
                    } else {
                        Text("Déjà permis").font(.text).foregroundStyle(Theme.secondary)
                    }
                }
                .help("Keyctl : demandé par Docker.")
                SwitchRow(Self.fuse, isOn: file.binding(.allowsFUSE))
                    .help("Peut bloquer le conteneur quand il est figé pour une sauvegarde.")
                SwitchRow(Self.nodes, isOn: file.binding(.allowsDeviceNodes))
                    .help("Mknod : expérimental, avec un noyau 5.3 ou plus récent.")
                OptionRow(Self.mounts) {
                    // One that has some already must be able to lose them.
                    if isUnprivileged, file[.mountableSystems].isEmpty {
                        Text("Privilégiés seulement").font(.text).foregroundStyle(Theme.secondary)
                    } else {
                        ToggleSet(choices: [Choice("nfs", "NFS"), Choice("cifs", "SMB")], selection: file.binding(.mountableSystems)).fixedSize()
                    }
                }
                .help("NFS et SMB (CIFS). Un serveur de fichiers qui ne répond plus peut alors bloquer l’hôte.")
                OptionRow(Self.privilege) { Text(isUnprivileged ? "Non" : "Oui").font(.text).foregroundStyle(isUnprivileged ? Theme.secondary : Theme.warning) }
                    .help("Choisi pour de bon à la création. Dans un conteneur privilégié, root est aussi root sur l’hôte.")
            }
        }
    }
}
