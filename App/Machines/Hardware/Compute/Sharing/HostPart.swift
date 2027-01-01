/// What a machine gets of its host.
nonisolated struct HostPart: Equatable, Sendable {
    /// What it is set to have.
    private(set) var amount: Double
    /// What it runs with now: nothing when it is off, and the old amount until a change has reached it.
    let held: Double
    /// What its host always leaves it. `nil` when the host takes nothing back.
    private(set) var guaranteed: Double?

    init(amount: Double, held: Double, guaranteed: Double? = nil) {
        (self.amount, self.held, self.guaranteed) = (amount, held, guaranteed)
    }

    enum Direction {
        case less, more
    }

    /// Whether the machine already runs with what it is set to have.
    var isNow: Bool { amount == held }

    /// To the round amount closest to where the edge is pulled.
    ///
    /// - Parameter end: where the bar stops.
    mutating func pull(to wanted: Double, on supply: HostSupply, upTo end: Double) {
        set(supply.good.detents.nearest(to: wanted, upTo: end), on: supply)
    }

    /// To the next round amount.
    mutating func step(_ direction: Direction, on supply: HostSupply) {
        let detents = supply.good.detents
        set(direction == .more ? detents.next(after: amount) : detents.previous(before: amount), on: supply)
    }

    /// Exactly that much, even under what was guaranteed, which then gives way.
    mutating func give(_ wanted: Double, on supply: HostSupply) {
        let wanted = max(supply.good.least, wanted)
        guaranteed = guaranteed.map { min($0, wanted) }
        set(wanted, on: supply)
    }

    /// Never more than the machine has.
    mutating func guarantee(_ wanted: Double, on supply: HostSupply) {
        guaranteed = min(amount, max(supply.good.least, supply.good.detents.nearest(to: wanted)))
    }

    /// Between what can be stepped or pulled. It stops on what is guaranteed, which would otherwise be lost on the way.
    func reach(on supply: HostSupply) -> ClosedRange<Double> {
        let least = max(supply.allowed.lowerBound, guaranteed ?? 0)
        return least...max(least, supply.allowed.upperBound)
    }

    private mutating func set(_ wanted: Double, on supply: HostSupply) {
        let reach = reach(on: supply)
        amount = min(reach.upperBound, max(reach.lowerBound, wanted))
    }
}
