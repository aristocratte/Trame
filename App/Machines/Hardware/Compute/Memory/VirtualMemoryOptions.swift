import ProxmoxKit
import SwiftUI

/// What the host may do with the memory of a virtual machine.
struct VirtualMemoryOptions: View {
    let file: MachineFile
    let version: String?

    private static let squeeze = OptionEntry(
        .minimumMemory, "Mémoire réductible", "arrow.down.right.and.arrow.up.left", keywords: "balloon ballooning ballon minimum minimale garantie"
    )
    private static let shares = OptionEntry(.memoryShares, "Priorité mémoire", "scalemass", keywords: "shares poids ballon")
    private static let balloon = OptionEntry("device", in: "balloon", "Ballon", "balloon", keywords: "balloon ballooning périphérique pilote virtio")
    private static let pages = OptionEntry(.hugePages, "Grandes pages", "square.stack.3d.up", keywords: "hugepages huge pages 2 Mo 1 Go")
    private static let keepsPages = OptionEntry(.keepsHugePages, "Garder les grandes pages", "tray.full", keywords: "keephugepages hugepages")
    private static let merges = OptionEntry(.mergesMemory, "Partager les pages identiques", "square.on.square", keywords: "ksm allow-ksm")

    /// Without the last one, which the search would offer to servers that do not have it.
    static let entries = [squeeze, shares, balloon, pages, keepsPages]

    private static let pageSizes = [Choice("", "Non"), Choice("any", "Au mieux"), Choice("2", "De 2\u{00A0}Mo"), Choice("1024", "De 1\u{00A0}Go")]

    var body: some View {
        let plan = file.memoryPlan
        AdvancedFold(entries: Self.entries, used: used) {
            OptionGrid {
                SwitchRow(Self.squeeze, isOn: canSqueeze)
                    .help("Quand l’hôte manque de mémoire, il peut en reprendre une partie. Dans Proxmox : balloon.")
                    // The switch that makes the other row appear.
                    .found(by: plan.guaranteed == nil ? [Self.shares] : [])
                if plan.guaranteed != nil {
                    NumberRow(Self.shares, value: shares, range: 0...50_000, prompt: String(Setting.memoryShares.fallback))
                        .help("Plus elle est haute, plus la machine garde sa mémoire quand l’hôte en manque. Dans Proxmox : shares.")
                        .transition(.opacity)
                }
                SwitchRow(Self.balloon, isOn: Binding { plan.balloon != .absent } set: { file.memoryPlan.setBalloon(isThere: $0) })
                    .disabled(plan.guaranteed != nil)
                    .help("Dit à l’hôte ce que la machine utilise vraiment, et lui permet d’en reprendre.")
                ShortPickerRow(Self.pages, selection: Binding { file.hugePages } set: { size in withAnimation(Motion.layout) { file.hugePages = size } }, choices: Self.pageSizes)
                    .help("Accélère les grosses machines. L’hôte doit en avoir réservé, et NUMA s’active avec.")
                    .found(by: file.isSet(.hugePages) ? [] : [Self.keepsPages])
                if file.isSet(.hugePages) {
                    SwitchRow(Self.keepsPages, isOn: file.binding(.keepsHugePages))
                        .help("Ne les rend pas à l’hôte quand la machine s’éteint : elles serviront au prochain démarrage.")
                }
                if version.isAtLeast("9.1") {
                    SwitchRow(Self.merges, isOn: file.binding(.mergesMemory))
                        .help("L’hôte ne garde qu’une fois ce que plusieurs machines ont en commun. Dans Proxmox : KSM.")
                }
            }
        }
    }

    /// `nil` as long as it is the usual one.
    private var shares: Binding<Int?> {
        Binding { file.isSet(.memoryShares) ? file[.memoryShares] : nil } set: { file[.memoryShares] = $0 ?? Setting.memoryShares.fallback }
    }

    private var canSqueeze: Binding<Bool> {
        Binding { file.memoryPlan.guaranteed != nil } set: { isOn in
            withAnimation(Motion.layout) {
                if isOn {
                    file.memoryPlan.guarantee(Int64(max(HostGood.memory.least, HostGood.memory(by: file.memoryPage).detents.nearest(to: Double(file.memoryPlan.size) / 2))))
                } else {
                    file.memoryPlan.guarantee(nil)
                    // Back to how it was, rather than with a balloon nobody asked for.
                    if file.setup.value?.next[.minimumMemory] == 0 { file.memoryPlan.setBalloon(isThere: false) }
                }
            }
        }
    }

    private var used: [OptionEntry] {
        [
            file.memoryPlan.guaranteed != nil ? Self.squeeze : nil, file.memoryPlan.balloon == .absent ? Self.balloon : nil, file.isSet(.hugePages) ? Self.pages : nil,
            version.isAtLeast("9.1") && file.isSet(.mergesMemory) ? Self.merges : nil,
        ].compactMap(\.self)
    }
}
