/// A row on its way to another place, among rows that all have the same height.
nonisolated struct RowDrag: Equatable {
    let origin: Int
    /// How far the pointer has gone.
    var distance: Double
    /// From the top of a row to the top of the next.
    let pitch: Double
    let count: Int

    /// Where it would land.
    var destination: Int {
        min(count - 1, max(0, origin + Int((distance / pitch).rounded())))
    }

    /// How far a row is from its usual place: the one that is held follows the pointer, the others make room.
    func shift(of row: Int) -> Double {
        if row == origin { return min(Double(count - 1 - origin) * pitch, max(-Double(origin) * pitch, distance)) }
        if origin < row, row <= destination { return -pitch }
        if destination <= row, row < origin { return pitch }
        return 0
    }
}
