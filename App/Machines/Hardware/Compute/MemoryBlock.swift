import ProxmoxKit
import SwiftUI

/// What a machine gets of its host's memory.
struct MemoryBlock: View, OptionHolder {
    let session: ServerSession
    let snapshot: ClusterSnapshot
    let machine: Machine
    let file: MachineFile

    private static let size = OptionEntry(.memory, "Mémoire", "memorychip", keywords: "ram memory taille")

    static func entries(for kind: Machine.Kind) -> [OptionEntry] {
        [size] + (kind == .virtualMachine ? VirtualMemoryOptions.entries : [Swap.entry])
    }

    var body: some View {
        let supply = HostSupply(of: .memory(by: machine.kind == .virtualMachine ? file.memoryPage : MemoryText.mebibyte), for: machine, in: snapshot)
        let host = supply.total.map { Int64($0) }
        let held = file.held(by: machine) { Double($0[.memory]) }
        Block(title: Metric.memory.title) {
            VStack(alignment: .leading, spacing: 18) {
                switch machine.kind {
                case .virtualMachine:
                    ShareEditor(entry: Self.size, supply: supply, machine: machine.name, part: Binding {
                        // Read each time: letters can be typed faster than the page is drawn.
                        let plan = file.memoryPlan
                        return HostPart(amount: Double(plan.size), held: held, guaranteed: plan.guaranteed.map(Double.init))
                    } set: { part in
                        file.memoryPlan = MemoryPlan(size: Int64(part.amount), minimum: part.guaranteed.map { Int64($0) } ?? file.memoryPlan.minimum)
                    }) {
                        if let guaranteed = file.memoryPlan.guaranteed {
                            Guarantee(amount: Binding { file.memoryPlan.guaranteed ?? guaranteed } set: { file.memoryPlan.guarantee($0) }, limit: file.memoryPlan.size, host: host)
                                .transition(.opacity)
                        }
                    }
                    VirtualMemoryOptions(file: file, version: session.version)
                case .container:
                    ShareEditor(entry: Self.size, supply: supply, machine: machine.name, part: Binding {
                        HostPart(amount: Double(file[.memory]), held: held)
                    } set: {
                        file[.memory] = Int64($0.amount)
                    }) {
                        Swap(amount: file.binding(.swap), host: host)
                    }
                }
            }
        } actions: {
            HostName(name: machine.node, detail: host.map { Amount.text($0) })
        }
    }
}

/// What the host always leaves a virtual machine, when it may take back the rest.
private struct Guarantee: View {
    @Binding var amount: Int64
    let limit: Int64
    let host: Int64?

    var body: some View {
        let least = Int64(HostGood.memory.least)
        HStack(spacing: 8) {
            Text("jamais moins de")
                .font(.text)
                .foregroundStyle(Theme.secondary)
            MemoryEntry(title: "Mémoire garantie", amount: $amount, range: least...max(least, limit), host: host)
                .frame(width: 84)
            ChangeMark(option: Setting.minimumMemory.option)
        }
        .help("Ce que l’hôte lui laisse même quand il manque de mémoire. Dans Proxmox : balloon.")
    }
}

/// What a container may put on the disk of its host once its memory is full.
private struct Swap: View {
    static let entry = OptionEntry(.swap, "Swap", "arrow.left.arrow.right", keywords: "échange mémoire virtuelle disque")

    @Binding var amount: Int64
    let host: Int64?

    var body: some View {
        HStack(spacing: 8) {
            Text("et").foregroundStyle(Theme.secondary)
            MemoryEntry(title: Self.entry.title, amount: $amount, range: 0...1 << 50, host: host)
                .frame(width: 84)
            Text("de swap").foregroundStyle(Theme.secondary)
            ChangeMark(Self.entry)
        }
        .font(.text)
        .found(as: Self.entry)
    }
}

extension MachineFile {
    /// The size of its huge pages, as Proxmox writes it. Empty: ordinary ones.
    ///
    /// Proxmox does not start a machine that has some without NUMA, or whose memory is not made of whole ones: they come with both.
    var hugePages: String {
        get { self[.hugePages] }
        set {
            self[.hugePages] = newValue
            if newValue.isEmpty {
                self[.keepsHugePages] = false
                // Back to how it was, rather than with something nobody asked for.
                self[.hasNUMA] = setup.value?.next[.hasNUMA] ?? false
            } else {
                self[.hasNUMA] = true
                if !self[.memory].isMultiple(of: memoryPage) { self[.memory] = (self[.memory] / memoryPage + 1) * memoryPage }
            }
        }
    }

    /// What a virtual machine takes its memory by. Pages of 2 Mo are what `any` falls back to.
    var memoryPage: Int64 {
        switch hugePages {
        case "": MemoryText.mebibyte
        case "1024": MemoryText.gibibyte
        default: 2 * MemoryText.mebibyte
        }
    }

    /// Of a virtual machine.
    var memoryPlan: MemoryPlan {
        get { MemoryPlan(size: self[.memory], minimum: self[.minimumMemory]) }
        set {
            self[.memory] = newValue.size
            self[.minimumMemory] = newValue.minimum
        }
    }
}
