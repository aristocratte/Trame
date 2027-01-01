import Foundation

public struct NodeDetails: Hashable, Sendable {
    /// `8.4.21`
    public let proxmoxVersion: String
    /// `6.8.12-4-pve`
    public let kernel: String
    public let processor: Processor
    /// Over the last 1, 5 and 15 minutes.
    public let loadAverage: [Double]
    public let swap: Usage

    public struct Processor: Hashable, Sendable {
        /// `Intel(R) Core(TM) i5-10500T CPU @ 2.30GHz`
        public let model: String
        public let cores: Int
        public let threads: Int

        public init(model: String, cores: Int, threads: Int) {
            self.model = model
            self.cores = cores
            self.threads = threads
        }
    }

    public init(proxmoxVersion: String, kernel: String, processor: Processor, loadAverage: [Double], swap: Usage) {
        self.proxmoxVersion = proxmoxVersion
        self.kernel = kernel
        self.processor = processor
        self.loadAverage = loadAverage
        self.swap = swap
    }
}

extension ProxmoxClient {
    public func details(of node: Node.ID) async throws(ProxmoxError) -> NodeDetails {
        try NodeDetails(status: await api.call(.get, ["nodes", node, "status"]))
    }
}

extension NodeDetails {
    fileprivate init(status: Payload) throws(ProxmoxError) {
        // `pve-manager/8.4.21/2606ac850d46da29`
        let manager = status["pveversion"]
        let version = (try manager.decode() as String).split(separator: "/")
        guard version.count > 1 else { throw .unexpectedResponse("\(manager.path): no version in \(manager.value)") }

        self.init(
            proxmoxVersion: String(version[1]),
            kernel: try Self.kernel(in: status),
            processor: try Processor(info: status["cpuinfo"]),
            loadAverage: try status["loadavg"].elements().map { load throws(ProxmoxError) in try load.decode() },
            swap: Usage(used: try status["swap"]["used"].decode(), total: try status["swap"]["total"].decode())
        )
    }

    private static func kernel(in status: Payload) throws(ProxmoxError) -> String {
        if let release: String = try status["current-kernel"]["release"].decodeIfPresent() { return release }
        // Older hosts only have a sentence: `Linux 6.8.12-4-pve #1 SMP …`
        let sentence = status["kversion"]
        let words = (try sentence.decode() as String).split(separator: " ")
        guard words.count > 1 else { throw .unexpectedResponse("\(sentence.path): no version in \(sentence.value)") }
        return String(words[1])
    }
}

extension NodeDetails.Processor {
    fileprivate init(info: Payload) throws(ProxmoxError) {
        let threads: Int = try info["cpus"].decode()
        // Proxmox counts the cores of one socket.
        let coresPerSocket: Int = try info["cores"].decodeIfPresent() ?? threads
        self.init(model: try info["model"].decode(), cores: coresPerSocket * (try info["sockets"].decodeIfPresent() ?? 1), threads: threads)
    }
}
