import Foundation

/// The sizes a bar can give to a disk: from what it has to all that its storage has left.
nonisolated struct SizeScale: Hashable, Sendable {
    /// In GiB. 0 for a disk that does not exist yet.
    let current: Double
    /// What the storage has left, in GiB.
    let free: Double

    /// In whole GiB. A disk can only grow.
    var smallest: Int { Int(current) + 1 }
    var largest: Int { max(smallest, Int(current + free)) }

    /// About a quarter more, in a round figure.
    var suggestion: Int {
        let more = max(1, current / 4)
        let step = [1, 2, 5, 10, 20, 50, 100].last { Double($0) <= more } ?? 1
        return min(largest, Int(((current + more) / Double(step)).rounded(.down)) * step)
    }

    /// What a bar of this width moves by: a round number, and never less than a point can point at.
    func step(over width: Double) -> Int {
        let finest = Double(largest) / max(1, width)
        return [1, 2, 5, 10, 20, 50, 100, 200, 500, 1000].first { Double($0) >= finest } ?? 1000
    }

    /// The size under a point of the bar.
    func size(at position: Double, over width: Double) -> Int {
        let step = step(over: width)
        let size = position / max(1, width) * Double(largest)
        return min(largest, max(smallest, Int((size / Double(step)).rounded()) * step))
    }

    /// The part of the bar a size takes, 0 to 1. The one of a size typed beyond the end is the whole bar.
    func share(of size: Double) -> Double {
        min(1, max(0, size / Double(largest)))
    }

    /// What the storage will have left, below zero when it does not have that much.
    func remainder(after size: Int) -> Double {
        free - (Double(size) - current)
    }
}
