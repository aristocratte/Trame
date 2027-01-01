import ProxmoxKit
import SwiftUI

/// How much of the processor's time a machine may take, whatever kind it is.
struct ProcessorTimeRows: View {
    let file: MachineFile

    static let limit = OptionEntry(.processorLimit, "Limite de calcul", "gauge.with.dots.needle.33percent", keywords: "cpulimit cpu processeur plafond")
    static let weight = OptionEntry(.processorWeight, "Priorité de calcul", "scalemass", keywords: "cpuunits cpu processeur poids unités")
    static let entries = [limit, weight]

    var body: some View {
        let limit = file[.processorLimit]
        // Proxmox writes 0 for no limit.
        NumberRow(Self.limit, value: Binding { limit } set: { file[.processorLimit] = $0 == 0 ? nil : $0 }, unit: (limit ?? 2) < 2 ? "cœur" : "cœurs", range: 0...128, prompt: "Aucune")
            .help("Jamais plus de temps de calcul que ce nombre de cœurs. Dans Proxmox : cpulimit.")
        NumberRow(Self.weight, value: file.binding(.processorWeight), range: 1...10_000, prompt: "100")
            .help("Sa part quand toutes les machines calculent en même temps. Dans Proxmox : cpuunits, 100 d’ordinaire.")
    }
}
