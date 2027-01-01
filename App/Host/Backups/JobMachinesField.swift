import ProxmoxKit
import SwiftUI

/// Which machines a scheduled backup takes: all of them and those to come, some, or whatever is in a pool.
struct JobMachinesField: View {
    @Binding var selection: BackupJob.Selection
    let machines: [Machine]
    let pools: [ResourcePool]

    private nonisolated enum Way: Hashable { case all, some, pool }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Segments(choices: [Choice(Way.all, "Toutes, même les prochaines"), Choice(.some, "Celles-ci")] + (pools.isEmpty ? [] : [Choice(.pool, "Un pool")]), selection: Binding { way } set: { change(to: $0) })
            if case .pool(let name) = selection {
                PickerField(title: "Pool", selection: Binding { name } set: { selection = .pool($0) }, choices: pools.map { Choice($0.id, $0.id) }).frame(width: 240)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 2), spacing: 8) {
                    ForEach(machines) { machine in
                        ChoiceLine(title: machine.name, detail: machine.reference, isSelected: taken.contains(machine.id)) { toggle(machine.id) }
                    }
                }
            }
        }
    }

    private var way: Way {
        switch selection {
        case .all: .all
        case .only: .some
        case .pool: .pool
        }
    }

    private var taken: Set<Machine.ID> {
        switch selection {
        case .all(let exceptions): Set(machines.map(\.id)).subtracting(exceptions)
        case .only(let ids): ids
        case .pool: []
        }
    }

    private func change(to way: Way) {
        let taken = taken
        withAnimation(Motion.layout) {
            selection = switch way {
            case .all: .all(except: taken.isEmpty ? [] : Set(machines.map(\.id)).subtracting(taken))
            case .some: .only(taken)
            case .pool: .pool(pools.first?.id ?? "")
            }
        }
    }

    private func toggle(_ id: Machine.ID) {
        switch selection {
        case .all(let exceptions): selection = .all(except: exceptions.symmetricDifference([id]))
        case .only(let ids): selection = .only(ids.symmetricDifference([id]))
        case .pool: break
        }
    }
}
