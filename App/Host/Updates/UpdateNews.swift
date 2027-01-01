import Foundation
import ProxmoxKit

/// What the updates of a host mean, said in a few words.
nonisolated struct UpdateNews {
    let families: [UpdateFamily]
    /// The flaws each of them closes, as far as its changelog has been read.
    let flaws: [UpdateFamily.ID: [String]]
    let software: HostSoftware?

    /// Which of them are wanted.
    enum Subject: Hashable { case all, flaws, restart }

    /// Whether the host has to start again before it runs what it has.
    enum Restart: Equatable {
        case needless
        /// Once this kernel is installed.
        case later(kernel: String)
        /// It is there, and another one runs.
        case awaited(kernel: String)
    }

    var restart: Restart {
        if let kernel = software?.waitingKernel { return .awaited(kernel: kernel.replacing(/-pve$/, with: "")) }
        guard let kernel = families.filter(\.isKernel).map(\.lead.available).max() else { return .needless }
        return .later(kernel: kernel.short)
    }

    /// One flaw is often closed in several places.
    var flawCount: Int { Set(flaws.values.joined()).count }

    /// Those that close some, by the name people know them by.
    var flawed: [UpdateFamily] { families.filter { flaws[$0.id]?.isEmpty == false } }

    func families(about subject: Subject) -> [UpdateFamily] {
        switch subject {
        case .all: families
        case .flaws: flawed
        case .restart: families.filter(\.isKernel)
        }
    }
}
