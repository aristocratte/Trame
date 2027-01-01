import ProxmoxKit
import SwiftUI

/// Which processor a virtual machine believes it has, and how it is wired to the real one.
struct VirtualProcessorOptions: View {
    let file: MachineFile
    /// Those the host can imitate.
    let models: [String]
    /// Its own, `Intel Core i5-10500T`.
    let host: String?
    /// How many the host has. `nil` when it does not answer.
    let threads: Int?
    let version: String?

    private static let model = OptionEntry(.processorModel, "Type de processeur", "cpu", keywords: "cpu type modèle host kvm64 x86-64-v2-AES x86-64-v3 migration")
    private static let sockets = OptionEntry(.sockets, "Sockets", "square.split.2x1", keywords: "socket cpu topologie licence")
    private static let plugged = OptionEntry(.pluggedProcessors, "Cœurs au départ", "powerplug", keywords: "vcpus démarrage hotplug à chaud")
    private static let numa = OptionEntry(.hasNUMA, "NUMA", "point.3.connected.trianglepath.dotted", keywords: "nœuds mémoire hotplug")
    private static let hidden = OptionEntry(.hidesHypervisor, "Cacher la virtualisation", "eye.slash", keywords: "hidden kvm hyperviseur nvidia pilote")
    private static let vendor = OptionEntry("hv-vendor-id", in: "cpu", "Identité Hyper-V", "person.text.rectangle", keywords: "hyper-v vendor id nvidia windows")
    private static let addressing = OptionEntry("phys-bits", in: "cpu", "Adresses mémoire", "ruler", keywords: "phys-bits physical bits adressage")
    private static let affinity = OptionEntry(.processorAffinity, "Affinité", "pin", keywords: "affinity cpuset épingler threads cœurs de l’hôte")
    private static let flags = OptionEntry(
        .processorFlags, "Drapeaux", "flag", keywords: "flags cpu processeur spectre meltdown " + ProcessorFlag.allCases.map(\.rawValue).joined(separator: " ")
    )

    private static let rare = [sockets] + ProcessorTimeRows.entries + [plugged, numa, hidden, vendor, addressing, affinity, flags]
    static let entries = [model] + rare

    /// Those of real processors.
    private static let addressSizes = [Choice("", "Selon le type"), Choice("host", "De l’hôte")] + [36, 39, 40, 42, 46, 48, 52].map { Choice(String($0), "\($0)\u{00A0}bits") }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text(Self.model.title)
                    .font(.label)
                    .foregroundStyle(Theme.secondary)
                ChangeMark(Self.model)
            }
            ProcessorTypeCards(models: models, selection: file.binding(.processorModel))
        }
        .found(as: Self.model)
        AdvancedFold(entries: Self.rare, used: used) {
            VStack(alignment: .leading, spacing: 18) {
                OptionGrid {
                    ShortPickerRow(Self.sockets, selection: Binding { file[.sockets] } set: { file.topology.split(between: $0) }, choices: file.topology.splits.map(split))
                        .help("Utile aux systèmes dont la licence compte les sockets.")
                    ProcessorTimeRows(file: file)
                    NumberRow(Self.plugged, value: Binding { file[.pluggedProcessors] } set: { file[.pluggedProcessors] = $0 == file.topology.total ? nil : $0 }, range: 1...file.topology.total, prompt: "Tous")
                        .help("Les autres pourront être branchés pendant que la machine tourne. Dans Proxmox : vcpus.")
                    SwitchRow(Self.numa, isOn: file.binding(.hasNUMA))
                        .disabled(file.isSet(.hugePages))
                        .help("Montre à la machine quelle mémoire est proche de quel processeur. Nécessaire aux grandes pages et à l’ajout à chaud.")
                    SwitchRow(Self.hidden, isOn: file.binding(.hidesHypervisor))
                        .help("Le système ne voit pas qu’il est dans une machine virtuelle. Certains pilotes Nvidia l’exigent.")
                    OptionRow(Self.vendor) {
                        TextEntry(title: Self.vendor.title, text: vendorName, prompt: "Par défaut").frame(width: 130)
                    }
                    .help("Le nom que Windows voit à la place de l’hyperviseur. Certains pilotes en attendent un précis.")
                    ShortPickerRow(Self.addressing, selection: Binding { file[processor: "phys-bits"] } set: { file[processor: "phys-bits"] = $0 }, choices: Self.addressSizes)
                        .help("Limite la mémoire que la machine peut adresser. Dans Proxmox : phys-bits.")
                }
                AffinityEditor(entry: Self.affinity, threads: threads, affinity: file.binding(.processorAffinity))
                FlagsEditor(entry: Self.flags, list: file.binding(.processorFlags), host: host, version: version)
            }
        }
    }

    /// Proxmox takes twelve letters and figures at most.
    private var vendorName: Binding<String> {
        Binding { file[processor: "hv-vendor-id"] } set: { typed in
            file[processor: "hv-vendor-id"] = String(typed.filter { $0.isASCII && ($0.isLetter || $0.isNumber) }.prefix(12))
        }
    }

    /// `2 × 3 cœurs`
    private func split(between sockets: Int) -> Choice<Int> {
        let cores = file.topology.total / sockets
        return Choice(sockets, "\(sockets) × \(cores) \(cores < 2 ? "cœur" : "cœurs")")
    }

    private var used: [OptionEntry] {
        [
            file.isSet(.sockets) ? Self.sockets : nil, file.isSet(.processorLimit) ? ProcessorTimeRows.limit : nil,
            file.isSet(.processorWeight) ? ProcessorTimeRows.weight : nil, file.isSet(.pluggedProcessors) ? Self.plugged : nil,
            file.isSet(.hasNUMA) ? Self.numa : nil, file.isSet(.hidesHypervisor) ? Self.hidden : nil,
            file[processor: "hv-vendor-id"].isEmpty ? nil : Self.vendor, file[processor: "phys-bits"].isEmpty ? nil : Self.addressing,
            file.isSet(.processorAffinity) ? Self.affinity : nil, file.isSet(.processorFlags) ? Self.flags : nil,
        ].compactMap(\.self)
    }
}

extension MachineFile {
    /// A part of the `cpu` option that ProxmoxKit has no setting for. Empty when it is not written.
    fileprivate subscript(processor field: String) -> String {
        get { Fields(self["cpu"] ?? "")[field] ?? "" }
        set {
            var fields = Fields(self["cpu"] ?? "")
            fields[field] = newValue.isEmpty ? nil : newValue
            self["cpu"] = fields.isEmpty ? nil : fields.text
        }
    }
}
