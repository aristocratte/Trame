struct TabStops {
    private var stops: [Bool] = []

    init(columns: Int) { fit(columns) }

    /// Every eight columns, where nothing else was asked.
    mutating func fit(_ columns: Int) {
        if columns < stops.count { stops.removeLast(stops.count - columns) }
        while stops.count < columns { stops.append(stops.count % 8 == 0) }
    }

    subscript(column: Int) -> Bool {
        get { stops[column] }
        set { stops[column] = newValue }
    }

    mutating func removeAll() { stops = Array(repeating: false, count: stops.count) }

    /// The last column when there is none.
    func next(after column: Int) -> Int { stops.indices.first { $0 > column && stops[$0] } ?? stops.count - 1 }
    func previous(before column: Int) -> Int { stops.indices.last { $0 < column && stops[$0] } ?? 0 }
}
