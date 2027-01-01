import ProxmoxKit
import SwiftUI

/// Machines and storages put together, so that something can be granted on all of them at once.
struct PoolsBlock: View {
    let desk: AccountsDesk
    let snapshot: ClusterSnapshot

    var body: some View {
        ReadingView(reading: desk.pools) { pools in
            Block(title: "Pools", detail: String(pools.count)) {
                if !pools.isEmpty { VStack(spacing: 2) { ForEach(pools) { row(for: $0) } } }
            } actions: {
                Button { desk.sheet = .pool(PoolDraft()) } label: { Label("Ajouter", systemImage: "plus") }.buttonStyle(.secondary)
            }
        }
    }

    private func row(for pool: ResourcePool) -> some View {
        let contents = snapshot.machines.filter { pool.machines.contains($0.id) }.map(\.name) + pool.storages.sorted().map { "stockage \($0)" }
        return ListRow(symbol: "square.stack.3d.up", title: pool.id, detail: [contents.isEmpty ? "Vide" : contents.joined(separator: ", "), pool.comment].filter { !$0.isEmpty }.joined(separator: "   ")) {
            IconButton(symbol: "slider.horizontal.3", title: "Modifier \(pool.id)") { desk.sheet = .pool(PoolDraft(pool)) }
            RemoveButton(title: "Supprimer", question: "Supprimer le pool \(pool.id)\u{00A0}?", consequence: "Ses machines et ses stockages restent. Les accès donnés sur lui sont perdus.") {
                desk.ask { link throws(ProxmoxError) in try await link.remove(pool) }
            }
        }
    }
}

nonisolated struct PoolDraft: Hashable {
    /// `nil` for a new one.
    let origin: ResourcePool?
    var pool: ResourcePool

    init(_ pool: ResourcePool? = nil) { (origin, self.pool) = (pool, pool ?? ResourcePool("")) }

    /// One pool can be in another, `lab/web`, on three levels at most.
    func check(among pools: [ResourcePool]) -> TypingCheck {
        if origin != nil { return .valid }
        let levels = pool.id.split(separator: "/", omittingEmptySubsequences: false)
        if levels.count > 1 {
            if levels.last?.isEmpty == true { return .unfinished("Il manque un nom après «\u{00A0}/\u{00A0}»") }
            if levels.count > 3 { return .wrong("Trois niveaux au plus") }
            let parent = levels.dropLast().joined(separator: "/")
            if !pools.contains(where: { $0.id == parent }) { return .wrong("Le pool \(parent) n’existe pas") }
        }
        return .name(pool.id, taken: pools.map(\.id), extra: "/")
    }
}

struct PoolSheet: View {
    let desk: AccountsDesk
    let snapshot: ClusterSnapshot
    @State var draft: PoolDraft

    var body: some View {
        let pools = desk.pools.value ?? []
        SheetFrame(
            title: draft.origin.map { "Modifier \($0.id)" } ?? "Nouveau pool", symbol: "square.stack.3d.up", confirmation: draft.origin == nil ? "Créer le pool" : "Enregistrer",
            isReady: draft.check(among: pools) == .valid && draft.pool != draft.origin
        ) {
            desk.ask(from: .pool(draft)) { [draft] link throws(ProxmoxError) in
                if let origin = draft.origin { try await link.change(origin, to: draft.pool) } else { try await link.add(draft.pool) }
            }
        } content: {
            if draft.origin == nil { Field(title: "Nom") { CheckedEntry(title: "Nom", text: $draft.pool.id, prompt: "lab", check: draft.check(among: pools)) } }
            Field(title: "Machines") {
                ToggleSet(choices: snapshot.machines.map { machine in Choice(String(machine.id), machine.name + (home(of: machine, among: pools).map { " (dans \($0))" } ?? "")) }, selection: Binding {
                    draft.pool.machines.map(String.init)
                } set: { draft.pool.machines = Set($0.compactMap(Int.init)) })
            }
            Field(title: "Stockages") {
                ToggleSet(choices: Set(snapshot.storages.map(\.name)).sorted().map { Choice($0, $0) }, selection: Binding { Array(draft.pool.storages) } set: { draft.pool.storages = Set($0) })
            }
            Field(title: "Note") { TextEntry(title: "Note", text: $draft.pool.comment) }
        }
    }

    /// A machine is in one pool at most: chosen here, it leaves the other.
    private func home(of machine: Machine, among pools: [ResourcePool]) -> String? { pools.first { $0.id != draft.origin?.id && $0.machines.contains(machine.id) }?.id }
}
