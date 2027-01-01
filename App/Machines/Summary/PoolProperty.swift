import ProxmoxKit
import SwiftUI

/// The pool the machine is in, and the way to another one. Nothing shows on a server that has none.
struct PoolProperty: View {
    let session: ServerSession
    let machine: Machine

    @State private var pools: [ResourcePool] = []
    @State private var isChoosing = false
    @State private var refusal: String?

    var body: some View {
        let home = pools.first { $0.machines.contains(machine.id) }
        VStack(spacing: 0) {
            if !pools.isEmpty {
                PropertyRow(title: "Pool", symbol: "square.stack.3d.up", open: { isChoosing = true }) {
                    Text(home?.id ?? "Aucun").foregroundStyle(home == nil ? Theme.secondary : Theme.ink)
                }
                .popover(isPresented: $isChoosing, arrowEdge: .leading) {
                    VStack(spacing: 6) {
                        ChoiceLine(title: "Aucun", isSelected: home == nil) { move(from: home, to: nil) }
                        ForEach(pools) { pool in
                            ChoiceLine(title: pool.id, detail: pool.comment.isEmpty ? nil : pool.comment, isSelected: pool.id == home?.id) { move(from: home, to: pool) }
                        }
                        if let refusal { Explanation(text: refusal) }
                    }
                    .padding(14)
                    .frame(width: 280)
                }
            }
        }
        .task(id: machine.id) { pools = await session.pools() }
        .onChange(of: isChoosing) { refusal = nil }
    }

    /// It leaves the one it was in by going to another.
    private func move(from old: ResourcePool?, to new: ResourcePool?) {
        guard old?.id != new?.id, let pool = new ?? old else { return isChoosing = false }
        var changed = pool
        if new == nil { changed.machines.remove(machine.id) } else { changed.machines.insert(machine.id) }
        Task {
            do throws(ProxmoxError) {
                try await session.link.parts.accounts.change(pool, to: changed)
                isChoosing = false
            } catch {
                refusal = error.explanation
            }
            pools = await session.pools()
        }
    }
}
