/// The numbers of a command: `38;2;255;0;0`, or `4:3` where the second one says more about the first.
struct Parameters {
    /// More than any command takes. The others are read and dropped.
    private static let most = 32
    private static let largest = 65_535

    /// -1 for one left out.
    private var numbers: [Int] = []
    private var joined: UInt32 = 0
    private var hasTooMany = false

    var count: Int { numbers.count }

    /// `nil` when it was left out: each command has its own idea of what that means.
    subscript(index: Int) -> Int? { index < numbers.count && numbers[index] >= 0 ? numbers[index] : nil }

    /// Comes after a colon.
    func isJoined(_ index: Int) -> Bool { index < numbers.count && joined & 1 << index != 0 }

    /// How many times to do something: once when it was left out, or when it is zero.
    func times(_ index: Int = 0) -> Int { max(self[index] ?? 1, 1) }

    mutating func removeAll() {
        numbers.removeAll(keepingCapacity: true)
        joined = 0
        hasTooMany = false
    }

    mutating func add(digit: UInt8) {
        guard !hasTooMany else { return }
        if numbers.isEmpty { numbers.append(-1) }
        let last = numbers.count - 1
        numbers[last] = min(max(numbers[last], 0) * 10 + Int(digit), Self.largest)
    }

    mutating func startNext(isJoined: Bool) {
        if numbers.isEmpty { numbers.append(-1) }
        guard numbers.count < Self.most else { return hasTooMany = true }
        if isJoined { joined |= 1 << numbers.count }
        numbers.append(-1)
    }
}
