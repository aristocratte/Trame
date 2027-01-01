import ProxmoxKit

/// The room of a storage, for a disk that is still to be made. In whole Go, as Proxmox is asked for one.
nonisolated struct StorageRoom: Stock {
    let total: Double?
    let taken: Double

    private static let unit = 1_073_741_824.0
    private static let sizes = 1...131_072

    /// - Parameter promised: what the other disks of the same machine will take there, in bytes.
    init(_ storage: Storage, promised: Int64 = 0) {
        total = storage.usage.map { Double($0.total) / Self.unit }
        taken = Double((storage.usage?.used ?? 0) + promised) / Self.unit
    }

    func amount(of size: Int) -> Double { Double(size) }
    func figure(of size: Int) -> (number: String, unit: String) { MemoryText.exact(Int64(size) << 30) }
    /// In bytes, like memory, and said the same way.
    func outlook(leaving left: Double) -> String { HostGood.memory.balance((left * Self.unit).rounded(), isNow: false) }

    func reach(of size: Int) -> ClosedRange<Double> { Double(Self.sizes.lowerBound)...Double(Self.sizes.upperBound) }

    /// Go by Go for a small disk, further and further for a large one: nobody presses a hundred times.
    func step(_ size: Int, _ direction: HostPart.Direction) -> Int {
        // The way down goes through the same sizes as the way up.
        let start = direction == .more ? size : size - 1
        let step = [(below: 16, 1), (64, 4), (256, 16), (1024, 64)].first { start < $0.below }?.1 ?? 256
        return held(direction == .more ? (size / step + 1) * step : start / step * step)
    }

    /// Never past what is left: more than that is a risk to be typed, not to be slipped into.
    func pull(_ size: Int, to x: Double, on strip: StripLayout) -> Int {
        SizeScale(current: 0, free: strip.limit).size(at: x, over: strip.x(of: strip.limit))
    }

    func read(_ text: String, over size: Int) -> Int? {
        guard let bytes = MemoryText.read(text, insteadOf: Int64(size) << 30, on: nil) else { return nil }
        let size = Int((Double(bytes) / Self.unit).rounded(.up))
        return Self.sizes.contains(size) ? size : nil
    }

    private func held(_ size: Int) -> Int { min(Self.sizes.upperBound, max(Self.sizes.lowerBound, size)) }
}
