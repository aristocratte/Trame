import ProxmoxKit

/// Where the snapshots of a machine come from, and the lines that show it.
///
/// Going back to a snapshot and taking another one from there opens a branch. What led to the present stays in the first lane.
nonisolated struct Lineage: Hashable {
    struct Line: Hashable {
        let lane: Int
        /// It leads to the machine as it is now.
        let isPast: Bool
    }

    struct Step: Hashable, Identifiable {
        let snapshot: Snapshot
        let lane: Int
        /// The lines of what was taken from this one, its own lane first.
        let arriving: [Line]
        /// The line to where it comes from itself.
        let leaving: Line?
        /// The lines that only go by.
        let passing: [Line]

        var id: Snapshot.ID { snapshot.id }
    }

    /// From the present down to the oldest.
    let steps: [Step]
    let laneCount: Int
    /// The line that leaves the present. `nil` when the machine comes from none of them.
    let present: Line?

    /// - Parameter origin: the snapshot the machine comes from, as it is now.
    init(_ snapshots: [Snapshot], origin: Snapshot.ID?) {
        let known = Dictionary(snapshots.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var past: Set<Snapshot.ID> = []
        var ancestor = origin.flatMap { known[$0] }
        while let snapshot = ancestor, past.insert(snapshot.id).inserted {
            ancestor = snapshot.parent.flatMap { known[$0] }
        }

        // What each lane is on its way to.
        var lanes: [Snapshot.ID?] = [origin.flatMap { known[$0]?.id }]
        func line(_ lane: Int) -> Line? {
            lanes[lane].map { Line(lane: lane, isPast: lane == 0 && past.contains($0)) }
        }

        present = line(0)
        var steps: [Step] = []
        var remaining = snapshots.sorted { ($0.takenAt, $0.id) > ($1.takenAt, $1.id) }
        while !remaining.isEmpty {
            // Nothing comes before what was taken from it, even when the clock of the host has gone back.
            // Snapshots that come from each other can only be a file edited by hand: any order will do.
            let expected = Set(remaining.compactMap { $0.parent == $0.id ? nil : $0.parent })
            let snapshot = remaining.remove(at: remaining.firstIndex { !expected.contains($0.id) } ?? 0)

            let ending = lanes.indices.filter { lanes[$0] == snapshot.id }
            let lane = ending.first ?? lanes.firstIndex(of: nil) ?? lanes.endIndex
            if lane == lanes.endIndex { lanes.append(nil) }
            let arriving = ending.compactMap(line)
            for lane in ending { lanes[lane] = nil }
            let passing = lanes.indices.compactMap(line)
            lanes[lane] = remaining.first { $0.id == snapshot.parent }?.id
            steps.append(Step(snapshot: snapshot, lane: lane, arriving: arriving, leaving: line(lane), passing: passing))
        }
        self.steps = steps
        laneCount = lanes.count
    }
}
