import ProxmoxKit
import SwiftUI

struct MigrateMachineSheet: View {
    let target: CommandTarget
    let done: () -> Void
    @State private var plan: MigrationPlan

    @Environment(Navigator.self) private var navigator

    init(target: CommandTarget, done: @escaping () -> Void) {
        (self.target, self.done) = (target, done)
        _plan = State(initialValue: MigrationPlan(machine: target.machine, disks: target.file.configuration.carriedVolumes, snapshot: target.snapshot))
    }

    var body: some View {
        SheetFrame(title: "Migrer \(target.machine.name)", symbol: MachineCommand.migrate.symbol, confirmation: "Migrer", isReady: plan.job != nil) {
            guard let job = plan.job else { return }
            target.launch(job)
            done()
        } content: {
            Field(title: "Vers") {
                ChoiceGrid(minimum: 160) {
                    ForEach(plan.nodes) { node in
                        NodeCard(node: node, isSelected: plan.destination == node.id, missing: plan.missing(on: node.id)) { plan.chosen = node.id }
                    }
                }
            }
            if let node = plan.destination, plan.canChooseStorages { places(on: node) }
            VStack(alignment: .leading, spacing: 2) {
                if let outlook = plan.outlook {
                    ForEach(outlook.devices, id: \.self) { obstacle("cable.connector", "\($0) est branché sur \(target.machine.node)") }
                    if let disc = outlook.disc { obstacle("opticaldisc", "\(disc.fileName) n’est que sur \(target.machine.node)") }
                }
                if plan.isOn {
                    switch target.machine.kind {
                    case .virtualMachine: fact("bolt", "Elle reste allumée pendant le trajet")
                    case .container: fact("arrow.clockwise", "Elle s’éteint, puis redémarre à l’arrivée")
                    }
                }
                if plan.localSize > 0 { fact("internaldrive", "\(Amount.text(plan.localSize)) à copier d’un serveur à l’autre") }
            }
        }
        .task {
            // Without an answer, what is known from here still holds.
            if let outlook = try? await target.session.link.parts.machines.outlook(of: target.machine) { plan.outlook = outlook }
        }
    }

    /// Where its disks go over there, by the storage they are on here.
    private func places(on node: Node.ID) -> some View {
        ForEach(plan.localStorages, id: \.self) { storage in
            AnswerRow(title: "Disques \(storage.withDe)", symbol: "internaldrive") {
                PickerField(
                    title: "Disques \(storage.withDe)", selection: Binding { plan.place(of: storage, on: node) ?? "" } set: { plan.moves[storage] = $0 },
                    choices: plan.places(on: node).map { Choice($0.name, $0.name) }
                )
                .frame(width: 200)
            }
        }
    }

    private func fact(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 11) {
            IconTile(symbol: symbol, side: 30)
            Text(text)
                .font(.label)
                .monospacedDigit()
                .foregroundStyle(Theme.ink)
        }
        .frame(minHeight: 40)
    }

    /// It has to be taken out before the machine can go.
    private func obstacle(_ symbol: String, _ title: String) -> some View {
        AnswerRow(title: title, symbol: symbol, tint: Theme.warning) {
            Button("Voir le matériel") {
                done()
                navigator.open(.machine(target.machine.id), tab: .hardware)
            }
            .buttonStyle(.secondary)
        }
    }
}

/// A node that can take the machine in, and how busy it is.
private struct NodeCard: View {
    let node: Node
    let isSelected: Bool
    let missing: [String]
    let select: () -> Void

    var body: some View {
        ChoiceCard(title: node.id, detail: detail, isSelected: isSelected, select: select) {
            if case .online(let load) = node.state {
                VStack(spacing: 9) {
                    Ticks(share: load.processor, color: Metric.processor.color, height: 12)
                    Ticks(share: load.memory.fraction, color: Metric.memory.color, height: 12)
                }
                .padding(.horizontal, 16)
            } else {
                Image(systemName: "powerplug").font(.system(size: 20)).foregroundStyle(Theme.muted)
            }
        }
        .disabled(!node.isOnline || !missing.isEmpty)
    }

    private var detail: String {
        guard case .online(let load) = node.state else { return "Hors ligne" }
        return missing.isEmpty ? "\(Amount.text(load.memory.free)) de mémoire" : "Sans \(missing.joined(separator: ", "))"
    }
}
