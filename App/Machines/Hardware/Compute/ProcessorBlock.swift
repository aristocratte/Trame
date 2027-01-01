import ProxmoxKit
import SwiftUI

/// What a machine gets of its host's processor.
struct ProcessorBlock: View, OptionHolder {
    let session: ServerSession
    let snapshot: ClusterSnapshot
    let machine: Machine
    let file: MachineFile

    private static let cores = OptionEntry(.cores, "Cœurs", "cpu", keywords: "processeur cpu vcpu cores threads")

    static func entries(for kind: Machine.Kind) -> [OptionEntry] {
        [cores] + (kind == .virtualMachine ? VirtualProcessorOptions.entries : [EveryCore.entry] + ProcessorTimeRows.entries)
    }

    var body: some View {
        let supply = HostSupply(of: .threads(by: machine.kind == .virtualMachine ? file.topology.sockets : 1), for: machine, in: snapshot)
        let threads = supply.total.map { Int($0) }
        let host = session.nodeDetails[machine.node]?.processor.name
        Block(title: Metric.processor.title) {
            VStack(alignment: .leading, spacing: 22) {
                switch machine.kind {
                case .virtualMachine:
                    ShareEditor(entry: Self.cores, supply: supply, machine: machine.name, part: Binding {
                        HostPart(amount: Double(file.topology.total), held: file.held(by: machine) { Double(Topology(in: $0).total) })
                    } set: {
                        file.topology.give(Int($0.amount))
                    })
                    VirtualProcessorOptions(file: file, models: session.offers[machine.node]?.processorModels ?? [], host: host, threads: threads, version: session.version)
                case .container:
                    let every = threads ?? Int(machine.limits.cores)
                    ShareEditor(entry: Self.cores, supply: supply, machine: machine.name, part: Binding {
                        HostPart(amount: Double(file[.cores] ?? every), held: file.held(by: machine) { Double($0[.cores] ?? every) })
                    } set: {
                        file[.cores] = Int($0.amount)
                    }) {
                        EveryCore(isOn: Binding { file[.cores] == nil } set: { isOn in
                            withAnimation(Motion.state) { file[.cores] = isOn ? nil : every }
                        })
                    }
                    OptionGrid { ProcessorTimeRows(file: file) }
                }
            }
        } actions: {
            HostName(name: machine.node, detail: host)
        }
    }
}

/// Without a number, a container has every core of its host, however many that makes.
private struct EveryCore: View {
    static let entry = OptionEntry("all", in: "cores", "Tous les cœurs de l’hôte", "square.grid.3x3", keywords: "cores illimité sans limite")

    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 10) {
            Text("ou tous ceux de l’hôte")
                .font(.text)
                .foregroundStyle(Theme.secondary)
            Switch(title: Self.entry.title, isOn: $isOn)
        }
        .found(as: Self.entry)
    }
}

extension Topology {
    init(in configuration: Configuration) {
        self.init(sockets: configuration[.sockets], cores: configuration[.cores] ?? 1, plugged: configuration[.pluggedProcessors])
    }
}

extension MachineFile {
    /// Of a virtual machine.
    var topology: Topology {
        get { Topology(in: configuration) }
        set {
            self[.sockets] = newValue.sockets
            self[.cores] = newValue.cores
            self[.pluggedProcessors] = newValue.plugged
        }
    }
}
