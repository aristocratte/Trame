import Foundation

public enum HistorySpan: String, Hashable, Sendable, CaseIterable {
    case hour, day, week, month, year
}

/// One averaged point of the history Proxmox records.
public struct UsageSample: Hashable, Sendable {
    public let date: Date
    /// 0 to 1.
    public let processor: Double
    public let memory: Usage
    /// Bytes per second, over the network.
    public let received: Double
    public let sent: Double
    /// Bytes per second, on the disks. Zero for a node, which does not report them.
    public let read: Double
    public let written: Double

    public init(date: Date, processor: Double, memory: Usage, received: Double, sent: Double, read: Double, written: Double) {
        self.date = date
        self.processor = processor
        self.memory = memory
        self.received = received
        self.sent = sent
        self.read = read
        self.written = written
    }
}

extension ProxmoxClient {
    /// Oldest first. Moments when the machine was off are missing.
    public func history(of machine: Machine, over span: HistorySpan) async throws(ProxmoxError) -> [UsageSample] {
        try await samples(at: machine.path, over: span, memory: (used: "mem", total: "maxmem"))
    }

    public func history(of node: Node.ID, over span: HistorySpan) async throws(ProxmoxError) -> [UsageSample] {
        try await samples(at: ["nodes", node], over: span, memory: (used: "memused", total: "memtotal"))
    }

    private func samples(
        at path: [String],
        over span: HistorySpan,
        memory: (used: String, total: String)
    ) async throws(ProxmoxError) -> [UsageSample] {
        let points = try await api.call(.get, path + ["rrddata"], ["timeframe": span.rawValue, "cf": "AVERAGE"])
        var samples: [UsageSample] = []
        for point in try points.elements() {
            if let sample = try UsageSample(point: point, memory: memory) { samples.append(sample) }
        }
        return samples.sorted { $0.date < $1.date }
    }
}

extension UsageSample {
    /// `nil` for a gap: the machine was off, or Proxmox has nothing to average yet.
    fileprivate init?(point: Payload, memory: (used: String, total: String)) throws(ProxmoxError) {
        let (processor, used, total) = (point["cpu"], point[memory.used], point[memory.total])
        if processor.isAbsent || used.isAbsent || total.isAbsent { return nil }
        self.init(
            date: try point["time"].decode(),
            processor: try processor.decodeShare(),
            memory: Usage(used: try used.decode(), total: try total.decode()),
            received: try point["netin"].decodeIfPresent() ?? 0,
            sent: try point["netout"].decodeIfPresent() ?? 0,
            read: try point["diskread"].decodeIfPresent() ?? 0,
            written: try point["diskwrite"].decodeIfPresent() ?? 0
        )
    }
}
