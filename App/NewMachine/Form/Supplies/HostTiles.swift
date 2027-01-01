import ProxmoxKit
import SwiftUI

/// The threads of its host a new machine will have.
struct ProcessorTile: View {
    let snapshot: ClusterSnapshot
    let draft: NewMachine

    var body: some View {
        let file = draft.file
        switch draft.kind {
        case .virtualMachine:
            let stock = HostSupply(of: .threads(by: file.topology.sockets), for: draft, in: snapshot)
            StockTile(metric: .processor, stock: stock, part: Binding { HostPart(amount: Double(file.topology.total), held: 0) } set: { file.topology.give(Int($0.amount)) })
        case .container:
            let stock = HostSupply(of: .threads(by: 1), for: draft, in: snapshot)
            // Without a number, it has all those of its host.
            let every = Int(stock.total ?? 1)
            StockTile(metric: .processor, stock: stock, part: Binding { HostPart(amount: Double(file[.cores] ?? every), held: 0) } set: { file[.cores] = Int($0.amount) })
        }
    }
}

/// The memory of its host a new machine will have.
struct MemoryTile: View {
    let snapshot: ClusterSnapshot
    let draft: NewMachine

    var body: some View {
        let file = draft.file
        let stock = HostSupply(of: .memory(by: draft.kind == .virtualMachine ? file.memoryPage : MemoryText.mebibyte), for: draft, in: snapshot)
        StockTile(metric: .memory, stock: stock, part: Binding {
            HostPart(amount: Double(file[.memory]), held: 0, guaranteed: draft.kind == .virtualMachine ? file.memoryPlan.guaranteed.map(Double.init) : nil)
        } set: { part in
            file[.memory] = Int64(part.amount)
            if let guaranteed = part.guaranteed { file.memoryPlan.guarantee(Int64(guaranteed)) }
        })
    }
}

extension HostSupply {
    /// The number being typed may be that of another machine, which keeps its share all the same.
    fileprivate init(of good: HostGood, for draft: NewMachine, in snapshot: ClusterSnapshot) {
        let nobody = Machine(id: 0, node: draft.node, kind: draft.kind, name: "", state: .stopped, limits: .init(cores: 0, memory: 0, disk: 0), tags: [], lock: nil)
        self.init(of: good, for: nobody, in: snapshot)
    }
}
