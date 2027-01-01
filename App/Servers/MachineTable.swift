import ProxmoxKit
import SwiftUI

/// Every machine of a server on one line each. A click opens it, a click on its picture chooses it, a click on a heading sorts.
struct MachineTable: View {
    let session: ServerSession
    let snapshot: ClusterSnapshot
    @Binding var chosen: Set<Machine.ID>
    let open: (Machine.ID) -> Void

    @AppStorage("machines.order") private var order = MachineColumn.reference
    @AppStorage("machines.descending") private var isDescending = false
    @State private var search = ""
    @State private var width = 0.0

    var body: some View {
        let columns = MachineColumn.allCases.filter { width >= $0.neededWidth }
        VStack(alignment: .leading, spacing: 4) {
            // Under ten, the eye is faster than a filter.
            if snapshot.machines.count > 9 { TextEntry(title: "Filtrer", text: $search, prompt: "Filtrer") }
            HStack(spacing: MachineColumn.spacing) {
                ForEach(columns) { column in
                    heading(column).column(column)
                }
            }
            .frame(height: 26)
            VStack(spacing: 2) {
                ForEach(machines) { machine in
                    MachineRow(session: session, machine: machine, columns: columns, isChosen: chosen.contains(machine.id), isChoosing: !chosen.isEmpty) {
                        withAnimation(Motion.layout) { _ = chosen.remove(machine.id) == nil ? chosen.insert(machine.id).inserted : false }
                    } open: { open(machine.id) }
                }
            }
        }
        .onGeometryChange(for: Double.self) { Double($0.size.width) } action: { width = $0 }
    }

    private func heading(_ column: MachineColumn) -> some View {
        Button {
            withAnimation(Motion.layout) {
                isDescending = order == column ? !isDescending : column.startsDescending
                order = column
            }
        } label: {
            HStack(spacing: 4) {
                Text(column.title)
                Image(systemName: isDescending ? "chevron.down" : "chevron.up")
                    .font(.system(size: 8, weight: .bold))
                    .opacity(order == column ? 1 : 0)
            }
            .font(.small)
            .foregroundStyle(order == column ? Theme.ink : Theme.secondary)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help("Trier par \(column.title.lowercased())")
    }

    private var machines: [Machine] {
        let found = search.isEmpty ? snapshot.machines : snapshot.machines.filter { machine in
            machine.name.localizedStandardContains(search) || String(machine.id).hasPrefix(search)
                || machine.tags.contains { $0.localizedStandardContains(search) }
        }
        return found.sorted { first, second in
            let ascending = order.compare(first, second, addresses: session.addresses)
            return ascending == .orderedSame ? first.id < second.id : (ascending == .orderedDescending) == isDescending
        }
    }
}

enum MachineColumn: String, CaseIterable, Identifiable {
    case reference, state, processor, memory, disk, address

    static let spacing = 18.0

    var id: Self { self }

    var title: String {
        switch self {
        case .reference: "Machine"
        case .state: "État"
        case .processor: "Processeur"
        case .memory: "Mémoire"
        case .disk: "Disque"
        case .address: "Adresse"
        }
    }

    /// `nil` takes what is left.
    var width: CGFloat? {
        switch self {
        case .reference: nil
        case .state: 104
        case .processor: 140
        case .memory: 190
        case .disk: 104
        case .address: 104
        }
    }

    /// The page width under which the column steps aside.
    var neededWidth: Double {
        switch self {
        case .reference, .memory: 0
        case .processor: 640
        case .state: 740
        case .disk: 860
        case .address: 960
        }
    }

    /// The largest consumers are what people sort for.
    var startsDescending: Bool {
        switch self {
        case .processor, .memory, .disk: true
        case .reference, .state, .address: false
        }
    }

    func compare(_ first: Machine, _ second: Machine, addresses: [Machine.ID: [String]]) -> ComparisonResult {
        func order<Value: Comparable>(_ value: (Machine) -> Value) -> ComparisonResult {
            let (a, b) = (value(first), value(second))
            return a < b ? .orderedAscending : a > b ? .orderedDescending : .orderedSame
        }
        return switch self {
        case .reference: order { $0.id }
        case .state: order { $0.load == nil ? 1 : 0 }
        case .processor: order { $0.load?.processor ?? -1 }
        case .memory: order { $0.load?.memory ?? -1 }
        case .disk: order { $0.limits.disk }
        case .address:
            switch (addresses[first.id]?.first, addresses[second.id]?.first) {
            case (let a?, let b?): a.localizedStandardCompare(b)
            case (nil, nil): .orderedSame
            // Nothing to read there: after the others.
            case (nil, _): .orderedDescending
            case (_, nil): .orderedAscending
            }
        }
    }
}

extension View {
    /// The same place for a heading and for what is under it.
    fileprivate func column(_ column: MachineColumn) -> some View {
        frame(minWidth: column.width, maxWidth: column.width ?? .infinity, alignment: .leading)
    }
}

private struct MachineRow: View {
    let session: ServerSession
    let machine: Machine
    let columns: [MachineColumn]
    let isChosen: Bool
    /// Some are chosen already: the next one is a click away, without looking for where to press.
    let isChoosing: Bool
    let choose: () -> Void
    let open: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button { NSEvent.modifierFlags.contains(.command) ? choose() : open() } label: {
            HStack(spacing: MachineColumn.spacing) {
                ForEach(columns) { column in
                    cell(column).column(column)
                }
            }
            .font(.text)
            .monospacedDigit()
            .lineLimit(1)
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 10)
            .frame(height: 54)
            .background(isHovered || isChosen ? Theme.well : .clear, in: .rect(cornerRadius: Radius.tile))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .overlay(alignment: .leading) {
            Button(action: choose) { ChoiceMark(isOn: isChosen).opacity(isHovered || isChoosing ? 1 : 0).contentShape(.rect) }
                .buttonStyle(.plain)
                .padding(.leading, 10)
                .help(isChosen ? "Ne plus choisir" : "Choisir")
                .accessibilityLabel("Choisir \(machine.name)")
                .accessibilityAddTraits(isChosen ? .isSelected : [])
        }
        .onHover { inside in withAnimation(Motion.hover) { isHovered = inside } }
        .padding(.horizontal, -10)
    }

    @ViewBuilder private func cell(_ column: MachineColumn) -> some View {
        switch column {
        case .reference:
            HStack(spacing: 12) {
                MachineTile(session: session, machine: machine).opacity(isHovered || isChoosing ? 0 : 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text(machine.name).font(.label)
                    Text(machine.reference).font(.small).foregroundStyle(Theme.secondary)
                }
            }
        case .state:
            let status = session.status(of: machine)
            Text(status.text).foregroundStyle(status.color == Theme.muted ? Theme.secondary : status.color)
        case .processor:
            if let load = machine.load {
                Measure(text: Amount.percent(load.processor), textWidth: 44, share: load.processor, color: Metric.processor.color)
            } else {
                Text(limit(machine.limits.cores) { "\(Amount.number($0)) cœur\($0 > 1 ? "s" : "")" }).foregroundStyle(Theme.secondary)
            }
        case .memory:
            if let load = machine.load {
                Measure(
                    text: Amount.text(load.memory, of: machine.limits.memory), textWidth: 100,
                    share: Usage(used: load.memory, total: machine.limits.memory).fraction, color: Metric.memory.color
                )
            } else {
                Text(limit(machine.limits.memory, Amount.text)).foregroundStyle(Theme.secondary)
            }
        case .disk:
            Text(machine.load?.disk.map { Amount.text($0, of: machine.limits.disk) } ?? limit(machine.limits.disk, Amount.text))
                .foregroundStyle(machine.load == nil ? Theme.secondary : Theme.ink)
        case .address:
            Text(session.addresses[machine.id]?.first ?? "").foregroundStyle(Theme.secondary)
        }
    }

    /// A machine that Proxmox has yet to look at has none.
    private func limit<Value: Numeric & Comparable>(_ value: Value, _ text: (Value) -> String) -> String { value > .zero ? text(value) : "–" }
}

/// Where the picture of a machine is, while it can be chosen.
private struct ChoiceMark: View {
    let isOn: Bool

    var body: some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(isOn ? Theme.accent : Theme.control)
            .overlay { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.onAccent).opacity(isOn ? 1 : 0) }
            .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.muted, lineWidth: 1.5).opacity(isOn ? 0 : 1) }
            .frame(width: 20, height: 20)
            .frame(width: 32, height: 32)
    }
}

private struct Measure: View {
    let text: String
    let textWidth: Double
    let share: Double
    let color: Color

    var body: some View {
        HStack(spacing: 10) {
            Text(text)
                .contentTransition(.numericText())
                .animation(Motion.state, value: text)
                .frame(width: textWidth, alignment: .leading)
            Ticks(share: share, color: color, height: 9)
        }
    }
}
