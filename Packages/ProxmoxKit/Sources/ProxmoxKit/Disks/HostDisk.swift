import Foundation

/// A disk that is really in a host.
public struct HostDisk: Hashable, Sendable, Identifiable {
    /// `/dev/nvme0n1`
    public let path: String
    /// `SSSTC CL1-8D256-HP`
    public let model: String
    public let kind: Kind
    public let size: Int64
    public let health: Health
    /// What is left of the life of an SSD, 0 to 1. `nil` for a disk that does not say.
    public let life: Double?
    /// What takes it as a whole: `LVM`, `ZFS`, `ext4`. `nil` for one that nothing uses, or that is cut in partitions.
    public let use: String?
    public let isMounted: Bool
    public let hasPartitionTable: Bool
    public let partitions: [Partition]

    public var id: String { path }

    public enum Kind: String, Hashable, Sendable {
        case nvme, ssd, hdd, usb
        case unknown
    }

    public enum Health: Hashable, Sendable {
        case good
        /// It says itself that it is about to fail.
        case failing
        /// It does not say, like most disks behind a controller or in a virtual machine.
        case unknown
    }

    public struct Partition: Hashable, Sendable, Identifiable {
        public let path: String
        public let size: Int64
        public let use: String?
        public let isMounted: Bool

        public var id: String { path }

        public init(path: String, size: Int64, use: String?, isMounted: Bool) { (self.path, self.size, self.use, self.isMounted) = (path, size, use, isMounted) }
    }

    public init(path: String, model: String, kind: Kind, size: Int64, health: Health, life: Double?, use: String?, isMounted: Bool = false, hasPartitionTable: Bool, partitions: [Partition]) {
        (self.path, self.model, self.kind, self.size, self.health, self.life) = (path, model, kind, size, health, life)
        (self.use, self.isMounted, self.hasPartitionTable, self.partitions) = (use, isMounted, hasPartitionTable, partitions)
    }

    /// Nothing is on it: something can be made of it.
    public var isFree: Bool { use == nil && partitions.isEmpty && !isMounted }
}

/// What a disk says of itself.
public struct DiskReport: Hashable, Sendable {
    public let health: HostDisk.Health
    /// Of a SATA disk.
    public let attributes: [Attribute]
    /// What an NVMe disk says, one fact for each line: `Power On Hours`, `12,345`.
    public let facts: [Fact]

    public struct Attribute: Hashable, Sendable, Identifiable {
        public let id: Int
        /// `Reallocated_Sector_Ct`
        public let name: String
        /// From 100 or 200 down. Under the threshold, the disk is failing.
        public let value: Int
        public let threshold: Int
        public let raw: String

        public init(id: Int, name: String, value: Int, threshold: Int, raw: String) { (self.id, self.name, self.value, self.threshold, self.raw) = (id, name, value, threshold, raw) }

        public var isFailing: Bool { threshold > 0 && value <= threshold }
    }

    public struct Fact: Hashable, Sendable {
        public let name: String
        public let value: String

        public init(name: String, value: String) { (self.name, self.value) = (name, value) }
    }

    public init(health: HostDisk.Health, attributes: [Attribute] = [], facts: [Fact] = []) { (self.health, self.attributes, self.facts) = (health, attributes, facts) }
}

extension ProxmoxClient {
    /// Asks each disk how it is: one that sleeps takes a few seconds.
    public func physicalDisks(of node: Node.ID) async throws(ProxmoxError) -> [HostDisk] {
        let entries = try await api.call(.get, ["nodes", node, "disks", "list"], ["include-partitions": "1"]).elements()
        var partitions: [String: [HostDisk.Partition]] = [:]
        for entry in entries {
            guard let parent: String = try entry["parent"].decodeIfPresent() else { continue }
            partitions[parent, default: []].append(HostDisk.Partition(
                path: try entry["devpath"].decode(), size: try entry["size"].decodeIfPresent() ?? 0, use: try entry["used"].decodeIfPresent(), isMounted: try entry["mounted"].decodeIfPresent() ?? false
            ))
        }
        var disks: [HostDisk] = []
        for entry in entries where entry["parent"].isAbsent { disks.append(try HostDisk(entry: entry, partitions: partitions)) }
        return disks.sorted(using: KeyPathComparator(\.path, comparator: .localizedStandard))
    }

    public func report(on disk: HostDisk.ID, of node: Node.ID) async throws(ProxmoxError) -> DiskReport {
        let answer = try await api.call(.get, ["nodes", node, "disks", "smart"], ["disk": disk])
        var attributes: [DiskReport.Attribute] = []
        if !answer["attributes"].isAbsent {
            for entry in try answer["attributes"].elements() {
                // Lined up on the right: `"  5"`.
                let number: String = try entry["id"].decodeIfPresent() ?? ""
                attributes.append(.init(
                    id: Int(number.trimmingCharacters(in: .whitespaces)) ?? -attributes.count, name: try entry["name"].decode(), value: try entry["value"].decodeIfPresent() ?? 0,
                    threshold: try entry["threshold"].decodeIfPresent() ?? 0, raw: try entry["raw"].decodeIfPresent() ?? ""
                ))
            }
        }
        return DiskReport(health: .init(try answer["health"].decodeIfPresent()), attributes: attributes, facts: DiskReport.facts(in: try answer["text"].decodeIfPresent() ?? ""))
    }

    /// Everything that is on it is lost.
    public func wipe(_ path: String, on node: Node.ID) async throws(ProxmoxError) -> TaskID {
        try TaskID(parsing: await api.call(.put, ["nodes", node, "disks", "wipedisk"], ["disk": path]).decode())
    }

    /// Gives a free disk the table its partitions are written in.
    public func prepare(_ disk: HostDisk.ID, on node: Node.ID) async throws(ProxmoxError) -> TaskID {
        try TaskID(parsing: await api.call(.post, ["nodes", node, "disks", "initgpt"], ["disk": disk]).decode())
    }
}

extension HostDisk {
    fileprivate init(entry: Payload, partitions: [String: [Partition]]) throws(ProxmoxError) {
        let path: String = try entry["devpath"].decode()
        let use: String? = try entry["used"].decodeIfPresent()
        let wear: Int? = try? entry["wearout"].decodeIfPresent()
        self.init(
            path: path, model: try entry["model"].decodeIfPresent() ?? "", kind: Kind(rawValue: try entry["type"].decodeIfPresent() ?? "") ?? .unknown, size: try entry["size"].decodeIfPresent() ?? 0,
            health: Health(try entry["health"].decodeIfPresent()), life: wear.map { Double($0) / 100 },
            // Proxmox says that for a disk that is only cut in pieces.
            use: use == "partitions" ? nil : use, isMounted: try entry["mounted"].decodeIfPresent() ?? false,
            hasPartitionTable: try entry["gpt"].decodeIfPresent() ?? false, partitions: partitions[path] ?? []
        )
    }
}

extension HostDisk.Health {
    init(_ text: String?) {
        self = switch text {
        case "PASSED", "OK": .good
        case let text? where text.hasPrefix("FAIL"): .failing
        default: .unknown
        }
    }
}

extension DiskReport {
    /// `Power On Hours:                     12,345`
    static func facts(in text: String) -> [Fact] {
        text.split(separator: "\n").compactMap { line in
            guard let colon = line.firstIndex(of: ":") else { return nil }
            let (name, value) = (line[..<colon].trimmingCharacters(in: .whitespaces), line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces))
            return name.isEmpty || value.isEmpty ? nil : Fact(name: name, value: value)
        }
    }
}
