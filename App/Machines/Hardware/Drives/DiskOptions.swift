import ProxmoxKit
import SwiftUI

/// What people set on the disk of a virtual machine.
struct DiskOptions: View {
    @Binding var draft: PartDraft
    /// The SCSI controller of the machine.
    let controller: String

    var body: some View {
        let slot = draft.slot
        let bus = DiskBus(slot: slot) ?? .scsi
        Field(title: "Cache") { CacheCards(selection: $draft.setting { .cache(of: $0) }) }
        OptionGrid(minimum: 230) {
            SwitchRow(OptionEntry(.discards(slot), "Rendre l’espace libéré", "scissors"), isOn: $draft.setting { .discards($0) })
                .help("Discard, ou TRIM\u{00A0}: ce que la machine efface redevient libre sur le stockage.")
            SwitchRow(OptionEntry(.looksLikeSSD(slot), "Émuler un SSD", "bolt"), isOn: $draft.setting { .looksLikeSSD($0) })
                .disabled(!bus.canLookLikeSSD)
                .help(bus.canLookLikeSSD ? "SSD emulation\u{00A0}: le système voit un SSD plutôt qu’un disque à plateaux." : "Pas sur le bus VirtIO")
            SwitchRow(OptionEntry(.hasOwnThread(slot), "Thread dédié", "arrow.triangle.branch"), isOn: $draft.setting { .hasOwnThread($0) })
                .disabled(!bus.canHaveOwnThread(with: controller))
                .help(bus.canHaveOwnThread(with: controller) ? "IO thread\u{00A0}: le disque a son propre thread sur le serveur." : "Sur le bus VirtIO, ou SCSI avec le contrôleur VirtIO SCSI single")
            SwitchRow(OptionEntry(.isReadOnly(slot), "Lecture seule", "pencil.slash"), isOn: $draft.setting { .isReadOnly($0) })
                .disabled(!bus.canBeReadOnly)
                .help(bus.canBeReadOnly ? "" : "Sur les bus SCSI et VirtIO")
            SwitchRow(OptionEntry(.isBackedUp(slot), "Dans les sauvegardes", "archivebox"), isOn: $draft.setting { .isBackedUp($0) })
            SwitchRow(OptionEntry(.isReplicated(slot), "Dans la réplication", "arrow.triangle.2.circlepath"), isOn: $draft.setting { .isReplicated($0) })
        }
    }
}

/// The rest of what Proxmox lets one set on such a disk.
struct FineDiskOptions: View {
    @Binding var draft: PartDraft
    /// A disk about to be made in a folder can be of several formats.
    var offersFormat = false

    var body: some View {
        let slot = draft.slot
        let bus = DiskBus(slot: slot) ?? .scsi
        Field(title: "Limites") { SpeedLimits(draft: $draft) }
        FieldGrid {
            Field(title: "Entrées-sorties asynchrones") {
                PickerField(title: "Entrées-sorties asynchrones", selection: $draft.setting { .asynchronousIO(of: $0) }, choices: [
                    Choice("", "Selon le stockage"), Choice("io_uring", "io_uring"), Choice("native", "native"), Choice("threads", "threads"),
                ])
            }
            if offersFormat {
                Field(title: "Format") {
                    PickerField(title: "Format", selection: $draft.setting { .imageFormat(of: $0) }, choices: [
                        Choice("", "Celui du stockage"), Choice("raw", "raw"), Choice("qcow2", "qcow2"), Choice("vmdk", "vmdk"),
                    ])
                }
            }
            Field(title: "Numéro de série") {
                CheckedEntry(title: "Numéro de série", text: $draft.setting { .serialNumber(of: $0) }, prompt: "Aucun", check: .serialNumber(draft[.serialNumber(of: slot)]))
            }
            if bus != .virtio {
                Field(title: "Nom mondial (WWN)") {
                    CheckedEntry(title: "Nom mondial (WWN)", text: $draft.setting { .worldWideName(of: $0) }, prompt: "Aucun", check: .worldWideName(draft[.worldWideName(of: slot)]))
                }
            }
            if bus.canBeNamed {
                Field(title: "Fabricant") {
                    CheckedEntry(title: "Fabricant", text: $draft.setting { .vendorName(of: $0) }, prompt: "QEMU", check: .label(draft[.vendorName(of: slot)], upTo: 8))
                }
                Field(title: "Modèle") {
                    CheckedEntry(title: "Modèle", text: $draft.setting { .productName(of: $0) }, prompt: "QEMU HARDDISK", check: .label(draft[.productName(of: slot)], upTo: 16))
                }
            }
            Field(title: "Si une écriture échoue") {
                PickerField(title: "Si une écriture échoue", selection: $draft.setting { .writeErrorAction(of: $0) }, choices: [
                    Choice("", "Pause si plus de place"), Choice("stop", "Toujours en pause"), Choice("report", "Prévenir le système"), Choice("ignore", "Ignorer"),
                ])
            }
            Field(title: "Si une lecture échoue") {
                PickerField(title: "Si une lecture échoue", selection: $draft.setting { .readErrorAction(of: $0) }, choices: [
                    Choice("", "Prévenir le système"), Choice("stop", "Mettre en pause"), Choice("ignore", "Ignorer"),
                ])
            }
        }
        OptionGrid(minimum: 230) {
            SwitchRow(OptionEntry(.detectsZeroes(slot), "Repérer les zéros", "circle.dashed"), isOn: $draft.setting { .detectsZeroes($0) })
                .help("Detect zeroes\u{00A0}: écrire des zéros ne prend pas de place sur le stockage.")
            SwitchRow(OptionEntry(.forgetsWrites(slot), "Oublier à l’arrêt", "eraser"), isOn: $draft.setting { .forgetsWrites($0) })
                .help("Snapshot mode\u{00A0}: ce qui est écrit sur ce disque est perdu quand la machine s’éteint.")
            SwitchRow(OptionEntry(.isShared(slot), "Sur tous les nœuds", "point.3.connected.trianglepath.dotted"), isOn: $draft.setting { .isShared($0) })
                .help("Shared\u{00A0}: pour un volume déjà partagé par ailleurs. Proxmox ne le partage pas lui-même.")
        }
    }

    /// Whether everything typed can be sent.
    static func isAcceptable(_ draft: PartDraft) -> Bool {
        let slot = draft.slot
        return [
            TypingCheck.serialNumber(draft[.serialNumber(of: slot)]), .worldWideName(draft[.worldWideName(of: slot)]),
            .label(draft[.vendorName(of: slot)], upTo: 8), .label(draft[.productName(of: slot)], upTo: 16),
        ].allSatisfy(\.isAcceptable)
    }
}

extension TypingCheck {
    /// Twenty bytes: a letter with an accent takes two.
    nonisolated static func serialNumber(_ text: String) -> TypingCheck {
        if text.isEmpty { return .empty }
        return text.utf8.count > 20 ? .wrong("Vingt caractères au plus") : .valid
    }

    /// Who a disk says it was made by, and what it says it is.
    nonisolated static func label(_ text: String, upTo limit: Int) -> TypingCheck {
        if text.isEmpty { return .empty }
        if text.contains(where: { !$0.isASCII || !($0.isLetter || $0.isNumber || "-_ ".contains($0)) }) { return .wrong("Des lettres sans accent, des chiffres, - et _") }
        return text.count > limit ? .wrong("\(limit) caractères au plus") : .valid
    }

    /// `0x5000c50015ea71aa`
    nonisolated static func worldWideName(_ text: String) -> TypingCheck {
        if text.isEmpty { return .empty }
        let example = "0x, puis seize chiffres et lettres de a à f"
        guard text.prefixMatch(of: /0(x[0-9A-Fa-f]{0,16})?$/) != nil else { return .wrong(example) }
        return text.count == 18 ? .valid : .unfinished(example)
    }
}
