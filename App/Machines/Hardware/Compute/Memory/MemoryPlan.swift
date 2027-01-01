/// The memory of a virtual machine, and what its host may do about it when it runs short.
nonisolated struct MemoryPlan: Equatable, Sendable {
    let size: Int64
    private(set) var balloon: Balloon

    enum Balloon: Equatable, Sendable {
        /// No such device: the host can neither take memory back nor see how much is used.
        case absent
        /// The host sees how much is used, and leaves it alone.
        case idle
        /// The host may take back everything above this.
        case squeezes(to: Int64)
    }

    /// - Parameter minimum: as Proxmox writes it. `nil`: always all of it. `0`: no balloon.
    init(size: Int64, minimum: Int64?) {
        self.size = size
        balloon = switch minimum {
        case nil: .idle
        case 0?: .absent
        case let minimum?: .squeezes(to: min(minimum, size))
        }
    }

    /// As Proxmox writes it.
    var minimum: Int64? {
        switch balloon {
        case .absent: 0
        case .idle: nil
        case .squeezes(let minimum): minimum
        }
    }

    /// What the host always leaves it, when it may take the rest.
    var guaranteed: Int64? {
        if case .squeezes(let minimum) = balloon { minimum } else { nil }
    }

    /// `nil` when the host must leave it everything.
    mutating func guarantee(_ amount: Int64?) {
        balloon = amount.map { .squeezes(to: min($0, size)) } ?? .idle
    }

    mutating func setBalloon(isThere: Bool) {
        balloon = isThere ? .idle : .absent
    }
}
