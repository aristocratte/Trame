/// How many letters fit. Never too few for a wide one, never so many that a broken layout eats the memory.
struct GridSize: Equatable {
    let columns: Int
    let rows: Int

    init(columns: Int, rows: Int) {
        self.columns = min(max(columns, 2), 1000)
        self.rows = min(max(rows, 1), 500)
    }
}
