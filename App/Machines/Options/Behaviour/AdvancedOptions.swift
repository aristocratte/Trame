import ProxmoxKit
import SwiftUI

/// What almost nobody changes on a virtual machine.
struct AdvancedOptions: View {
    let session: ServerSession
    let machine: Machine
    let file: MachineFile
    let snippets: [Volume.ID]

    private static let kvm = OptionEntry(.usesKVM, "Accélération KVM", "hare", keywords: "kvm virtualisation matérielle hardware virtualization")
    private static let acpi = OptionEntry(.hasACPI, "ACPI", "powerplug", keywords: "acpi extinction")
    private static let frozen = OptionEntry(.startsFrozen, "Démarrer en pause", "pause", keywords: "freeze cpu startup figé moniteur")
    private static let start = OptionEntry(.clockStart, "Date de départ", "calendar", keywords: "startdate rtc horloge démarrage")
    private static let drift = OptionEntry(.fixesTimeDrift, "Rattraper le retard de l’horloge", "clock.arrow.2.circlepath", keywords: "tdf time drift fix dérive")
    private static let folders = OptionEntry(.sharesFoldersOverSpice, "Dossiers SPICE", "folder", keywords: "spice_enhancements foldersharing webdav partagés")
    private static let video = OptionEntry(.spiceVideoStreaming, "Vidéo SPICE", "play.rectangle", keywords: "spice_enhancements videostreaming streaming compression")
    private static let state = OptionEntry(.stateStorage, "Stockage d’état", "moon.zzz", keywords: "vmstatestorage hibernation veille prolongée état mémoire")
    private static let hook = OptionEntry(.hookScript, "Script associé", "scroll", keywords: "hookscript hook script accroche snippets")
    private static let identity = OptionEntry(.systemIdentity, "Identité du matériel", "barcode", keywords: "smbios smbios1 uuid fabricant série dmidecode serial")
    private static let arguments = OptionEntry(.extraArguments, "Arguments de KVM", "chevron.left.forwardslash.chevron.right", keywords: "args qemu kvm arguments ligne de commande")

    static let entries = [kvm, acpi, frozen, start, drift, folders, video, state, hook, identity] + MemoryEncryption.entries + [arguments]

    @State private var isNaming = false

    var body: some View {
        AdvancedFold(entries: Self.entries, used: used) {
            VStack(alignment: .leading, spacing: 2) {
                OptionGrid {
                    SwitchRow(Self.kvm, isOn: file.binding(.usesKVM)).help("Sans elle, le processeur est imité, et la machine devient très lente.")
                    SwitchRow(Self.acpi, isOn: file.binding(.hasACPI)).help("Permet d’éteindre la machine proprement.")
                    ClockStartRow(entry: Self.start, file: file)
                    SwitchRow(Self.drift, isOn: file.binding(.fixesTimeDrift)).help("Pour un vieux Windows dont l’horloge retarde.")
                    spiceRow(Self.folders, isSet: file[.sharesFoldersOverSpice]) {
                        Switch(title: Self.folders.title, isOn: file.binding(.sharesFoldersOverSpice))
                    }
                    .help("Demande spice-webdavd dans la machine.")
                    spiceRow(Self.video, isSet: file[.spiceVideoStreaming] != "off") {
                        Segments(choices: [Choice("off", "Non"), Choice("filter", "Filtrée"), Choice("all", "Toute")], selection: file.binding(.spiceVideoStreaming))
                    }
                    .help("Compresse les vidéos : plus fluide, moins net.")
                    PickerRow(Self.state, selection: file.binding(.stateStorage), choices: stateStorages)
                        .help("Où va sa mémoire quand elle est mise en veille prolongée, ou gardée dans un instantané.")
                    SnippetRow(Self.hook, selection: file.binding(.hookScript), among: snippets).help("Un script de l’hôte, lancé à chaque étape de la vie de la machine.")
                    SwitchRow(Self.frozen, isOn: file.binding(.startsFrozen)).help("Son processeur attend un ordre du moniteur de QEMU pour commencer.")
                    OptionRow(Self.identity) {
                        Button("Modifier") { isNaming = true }.buttonStyle(.secondary)
                    }
                    .help("SMBIOS : ce que la machine lit sur l’étiquette de son ordinateur.")
                    MemoryEncryption(session: session, machine: machine, file: file)
                }
                OptionRow(Self.arguments) {
                    TextEntry(title: Self.arguments.title, text: file.binding(.extraArguments), prompt: "Aucun").frame(minWidth: 200, maxWidth: 640)
                }
                .help("Ajoutés tels quels à la commande de la machine. Seul root peut les changer.")
            }
        }
        .sheet(isPresented: $isNaming) { IdentitySheet(identity: file[.systemIdentity]) { file[.systemIdentity] = $0 } }
    }

    /// Without a SPICE display it would do nothing. What is set already can still be taken back.
    private func spiceRow(_ entry: OptionEntry, isSet: Bool, @ViewBuilder control: () -> some View) -> some View {
        OptionRow(entry) {
            if isSet || VirtualDisplay(file[.display])?.hasSpice == true {
                control()
            } else {
                Text("Sans affichage SPICE").font(.text).foregroundStyle(Theme.secondary)
            }
        }
    }

    private var stateStorages: [Choice<String>] {
        [Choice("", "Automatique")] + (session.snapshot?.diskStorages(for: machine) ?? []).map { Choice($0.name, $0.name) }
    }

    /// Named while the rest is folded away. An identity always has a UUID, which says nothing.
    private var used: [OptionEntry] {
        var identity = file[.systemIdentity]
        identity.uuid = ""
        let states: [(OptionEntry, Bool)] = [
            (Self.kvm, !file[.usesKVM]), (Self.acpi, !file[.hasACPI]), (Self.frozen, file[.startsFrozen]), (Self.start, file[.clockStart] != "now"),
            (Self.drift, file[.fixesTimeDrift]), (Self.folders, file[.sharesFoldersOverSpice]), (Self.video, file[.spiceVideoStreaming] != "off"),
            (Self.state, !file[.stateStorage].isEmpty), (Self.hook, !file[.hookScript].isEmpty), (Self.identity, identity != SystemIdentity()),
            (MemoryEncryption.entries[0], !file[.memoryEncryption].isEmpty || !file[.intelMemoryEncryption].isEmpty), (Self.arguments, !file[.extraArguments].isEmpty),
        ]
        return states.filter(\.1).map(\.0)
    }
}

/// The date the clock starts from. Empty stands for the present, which Proxmox calls `now`.
private struct ClockStartRow: View {
    let entry: OptionEntry
    let file: MachineFile

    var body: some View {
        OptionRow(entry) {
            GuardedEntry(
                entry: entry, file: file, text: Binding { shown(file[.clockStart]) } set: { file[.clockStart] = $0.isEmpty ? "now" : $0 },
                kept: shown(file.kept[.clockStart]), prompt: "Maintenant", rule: .moment
            )
            .frame(width: 172)
        }
        .help("La date que donne son horloge à l’allumage.")
    }

    private func shown(_ date: String) -> String { date == "now" ? "" : date }
}
