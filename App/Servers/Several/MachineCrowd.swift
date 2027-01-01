import Foundation
import ProxmoxKit

/// Several machines chosen together, and which of them a command is good for.
nonisolated struct MachineCrowd: Equatable {
    let machines: [Machine]
    /// Those that are in the middle of something already.
    var busy: Set<Machine.ID> = []

    /// A command only goes to those it makes sense for: nobody has to sort them out first.
    func targets(of action: PowerAction) -> [Machine] {
        machines.filter { !busy.contains($0.id) && ($0.load == nil) == (action == .start) }
    }

    var backUpTargets: [Machine] { machines.filter { !busy.contains($0.id) } }
}

nonisolated extension [Machine] {
    /// `accueil-web, vitrine-web et home-lab`
    var sentence: String { map(\.name).formatted(.list(type: .and).locale(Locale(identifier: "fr"))) }
}
