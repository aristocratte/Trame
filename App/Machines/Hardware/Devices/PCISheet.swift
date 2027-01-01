import ProxmoxKit
import SwiftUI

/// A PCI card of the server handed to a virtual machine.
struct PCISheet: View {
    let session: ServerSession
    let machine: Machine
    let file: MachineFile
    let isNew: Bool

    @State private var draft: PartDraft
    @State private var source: DeviceSource

    init(session: ServerSession, machine: Machine, file: MachineFile, draft: PartDraft, isNew: Bool) {
        (self.session, self.machine, self.file, self.isNew) = (session, machine, file, isNew)
        _draft = State(initialValue: draft)
        _source = State(initialValue: DeviceSource(of: draft))
    }

    var body: some View {
        SheetFrame(title: "Périphérique PCI", symbol: DeviceKind.pci.symbol, confirmation: isNew ? "Ajouter" : "Valider", isReady: isReady, width: 600) {
            source.write(in: &draft)
            file.plug(draft)
        } content: {
            form
        }
        .environment(nil as MachineFile?)
    }

    @ViewBuilder private var form: some View {
        let slot = draft.slot
        let isQ35 = file[.chipset].contains("q35")
        DeviceSourceField(kind: .pci, devices: session.offers[machine.node]?.pciDevices ?? [], source: $source)
        OptionGrid(minimum: 230) {
            if source.mode == .server {
                SwitchRow(OptionEntry(.pciDevice(of: slot), "Toutes ses fonctions", "square.stack.3d.up"), isOn: Binding { PCIAddress.hasAllFunctions(source.identifier) } set: { all in
                    source.identifier = PCIAddress.withoutFunction(source.identifier) + (all ? "" : ".0")
                })
                .disabled(source.identifier.isEmpty)
                .help("All functions\u{00A0}: une carte graphique et sa sortie son, par exemple.")
            }
            SwitchRow(OptionEntry(.isPCIExpress(slot), "PCI Express", "bolt"), isOn: $draft.setting { .isPCIExpress($0) })
                .disabled(!isQ35)
                .help(isQ35 ? "" : "Avec le chipset q35")
            SwitchRow(OptionEntry(.isMainGraphics(slot), "Écran principal", "display"), isOn: $draft.setting { .isMainGraphics($0) })
                .help("Primary GPU\u{00A0}: l’écran de la machine sort de cette carte.")
            SwitchRow(OptionEntry(.exposesFirmware(slot), "Montrer sa ROM", "memorychip"), isOn: $draft.setting { .exposesFirmware($0) })
                .help("ROM-Bar")
        }
        AdvancedFold {
            FieldGrid {
                Field(title: "Tranche de carte (mdev)") {
                    CheckedEntry(title: "Tranche de carte (mdev)", text: $draft.setting { .mediatedDevice(of: $0) }, prompt: "nvidia-63", check: .valid)
                        .help("Mediated device\u{00A0}: une carte partagée entre plusieurs machines.")
                }
                Field(title: "Fichier de ROM") {
                    CheckedEntry(title: "Fichier de ROM", text: $draft.setting { .firmwareFile(of: $0) }, prompt: "vbios.bin", check: .valid)
                        .help("Dans /usr/share/kvm sur le serveur")
                }
                ForEach(claims, id: \.title) { claim in
                    Field(title: claim.title) {
                        CheckedEntry(title: claim.title, text: claim.text, prompt: "Celui de la carte", check: .hexadecimal(claim.text.wrappedValue))
                    }
                }
            }
        }
    }

    /// What the card says it is, for a system that only takes some.
    private var claims: [(title: String, text: Binding<String>)] {
        [
            ("Fabricant annoncé", $draft.setting { .claimedVendor(of: $0) }), ("Modèle annoncé", $draft.setting { .claimedDevice(of: $0) }),
            ("Marque annoncée", $draft.setting { .claimedSubVendor(of: $0) }), ("Modèle de la marque", $draft.setting { .claimedSubDevice(of: $0) }),
        ]
    }

    private var isReady: Bool {
        DeviceSourceField.check(source, for: .pci) == .valid && claims.allSatisfy { TypingCheck.hexadecimal($0.text.wrappedValue).isAcceptable }
    }
}

extension TypingCheck {
    /// `0x10de`
    nonisolated fileprivate static func hexadecimal(_ text: String) -> TypingCheck {
        if text.isEmpty { return .empty }
        let example = "0x, puis quatre chiffres et lettres de a à f"
        guard text.prefixMatch(of: /0(x[0-9A-Fa-f]{0,4})?$/) != nil else { return .wrong(example) }
        return text.count == 6 ? .valid : .unfinished(example)
    }
}
