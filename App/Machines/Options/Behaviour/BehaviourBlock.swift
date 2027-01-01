import ProxmoxKit
import SwiftUI

/// What the machine lets others do to it, and how it stands on its host.
struct BehaviourBlock: View, OptionHolder {
    let session: ServerSession
    let machine: Machine
    let file: MachineFile
    let snippets: [Volume.ID]

    private static let protection = OptionEntry(.isProtected, "Empêcher la suppression", "lock", keywords: "protection protected supprimer delete")
    private static let hook = OptionEntry(.hookScript, "Script associé", "scroll", keywords: "hookscript hook script accroche snippets")

    // Virtual machines.
    private static let reboot = OptionEntry(.mayReboot, "Autoriser les redémarrages", "arrow.clockwise", keywords: "reboot no-reboot")
    private static let tablet = OptionEntry(.hasTablet, "Pointeur de tablette", "cursorarrow.motionlines", keywords: "tablet souris mouse pointer console usb")
    private static let keyboard = OptionEntry(.keyboard, "Clavier", "keyboard", keywords: "keyboard layout console vnc azerty qwerty disposition")
    private static let clock = OptionEntry(.usesLocalTime, "Horloge", "clock", keywords: "localtime rtc heure locale utc")
    private static let hotplug = OptionEntry(.hotplug, "Branchement à chaud", "bolt", keywords: "hotplug disque réseau usb mémoire cpu cloudinit")

    // Containers.
    private static let log = OptionEntry(.logsMore, "Journal détaillé au démarrage", "text.magnifyingglass", keywords: "debug log lxc")
    private static let entryPoint = OptionEntry(.entryPoint, "Point d’entrée", "arrow.right.to.line", keywords: "entrypoint init oci premier programme")

    static func entries(for kind: Machine.Kind) -> [OptionEntry] {
        switch kind {
        case .virtualMachine: [protection, reboot, tablet, keyboard, clock, hotplug] + AdvancedOptions.entries
        // Without what came with Proxmox VE 9.1: the search would offer it to every server.
        case .container: [protection, hook, log]
        }
    }

    var body: some View {
        Block(title: "Comportement") {
            switch machine.kind {
            case .virtualMachine: virtualMachine
            case .container: container
            }
        }
    }

    private var virtualMachine: some View {
        VStack(alignment: .leading, spacing: 12) {
            OptionGrid {
                SwitchRow(Self.protection, isOn: file.binding(.isProtected)).help("Protection : Proxmox refuse de supprimer la machine et ses disques.")
                SwitchRow(Self.reboot, isOn: file.binding(.mayReboot)).help("Sans cela, la machine s’arrête au lieu de redémarrer.")
                SwitchRow(Self.tablet, isOn: file.binding(.hasTablet)).help("Dans la console, la flèche suit exactement la souris.")
                PickerRow(Self.keyboard, selection: file.binding(.keyboard), choices: KeyboardLayout.choices).help("Celui que la console imite.")
                OptionRow(Self.clock) {
                    Segments(choices: [Choice(nil, "Auto"), Choice(true, "Locale"), Choice(false, "UTC")], selection: file.binding(.usesLocalTime))
                }
                .help("Auto : l’heure locale pour Windows, l’heure universelle pour les autres.")
            }
            HotplugEditor(entry: Self.hotplug, file: file)
            AdvancedOptions(session: session, machine: machine, file: file, snippets: snippets)
        }
    }

    private var container: some View {
        VStack(alignment: .leading, spacing: 12) {
            OptionGrid {
                SwitchRow(Self.protection, isOn: file.binding(.isProtected)).help("Protection : Proxmox refuse de supprimer le conteneur et ses volumes.")
                SnippetRow(Self.hook, selection: file.binding(.hookScript), among: snippets).help("Un script de l’hôte, lancé à chaque étape de la vie du conteneur.")
                SwitchRow(Self.log, isOn: file.binding(.logsMore))
                if session.version.isAtLeast("9.1") {
                    TextRow(Self.entryPoint, text: entryPoint, prompt: Setting.entryPoint.fallback)
                }
            }
            if session.version.isAtLeast("9.1") { EnvironmentEditor(file: file) }
        }
        .standsIn(for: session.version.isAtLeast("9.1") ? [] : [Self.entryPoint] + EnvironmentEditor.entries)
    }

    /// Empty is the usual one: written out, it would come back as soon as it is erased.
    private var entryPoint: Binding<String> {
        Binding { file[.entryPoint] == Setting.entryPoint.fallback ? "" : file[.entryPoint] } set: { file[.entryPoint] = $0 }
    }
}

/// What may be added to a virtual machine while it runs.
private struct HotplugEditor: View {
    let entry: OptionEntry
    let file: MachineFile

    private static let choices = [
        Choice("disk", "Disques"), Choice("network", "Cartes réseau"), Choice("usb", "USB"), Choice("memory", "Mémoire"), Choice("cpu", "Processeurs"),
        Choice("cloudinit", "Cloud-init"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            OptionCaption(entry)
            ToggleSet(choices: Self.choices, selection: file.binding(.hotplug))
            if file[.hotplug].contains("memory"), !file[.hasNUMA] {
                // The machine would refuse to start.
                HStack(spacing: 12) {
                    StateText(text: "La mémoire à chaud a besoin de NUMA", color: Theme.warning)
                    Button("Activer NUMA") { withAnimation(Motion.layout) { file[.hasNUMA] = true } }.buttonStyle(.secondary)
                }
                .transition(.opacity)
            }
        }
        .found(as: entry)
        .animation(Motion.layout, value: file[.hotplug])
    }
}
