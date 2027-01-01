/// A database the server sends its figures to every ten seconds: load, memory, traffic and disks of the hosts, the machines and the storages.
public struct MetricServer: Hashable, Sendable, Identifiable {
    /// `maison`. It never changes.
    public let id: String
    public var isOn = true
    /// A name or an address: `influx.example.com`
    public var server: String
    public var port: Int
    public var kind: Kind
    /// Bytes in a packet, 1500 when it is not set.
    public var packetSize: Int?
    /// Seconds it is waited for, 1 when it is not set.
    public var patience: Int?

    public enum Kind: Hashable, Sendable {
        case influx(Influx)
        case graphite(Graphite)
        /// One this app does not set: `opentelemetry`
        case other(String)
    }

    public struct Influx: Hashable, Sendable {
        public var transport = Transport.http
        /// `proxmox` when it is empty.
        public var organisation = ""
        /// `proxmox` when it is empty.
        public var bucket = ""
        /// Between the address and what InfluxDB answers to, behind a proxy.
        public var prefix = ""
        public var checksCertificate = true
        /// Bytes in one request, 25 000 000 when it is not set.
        public var requestSize: Int?

        public enum Transport: String, CaseIterable, Hashable, Sendable { case http, https, udp }

        public init() {}
    }

    public struct Graphite: Hashable, Sendable {
        public var isTCP = false
        /// `proxmox` when it is empty.
        public var path = ""

        public init() {}
    }

    public init(_ id: String, server: String, port: Int, kind: Kind) { (self.id, self.server, self.port, self.kind) = (id, server, port, kind) }

    /// `influxdb`
    public var type: String {
        switch kind {
        case .influx: "influxdb"
        case .graphite: "graphite"
        case .other(let type): type
        }
    }
}

extension ProxmoxClient {
    public func metricServers() async throws(ProxmoxError) -> [MetricServer] {
        var servers: [MetricServer] = []
        for entry in try await api.call(.get, Self.metrics).elements() {
            let id: String = try entry["id"].decode()
            servers.append(try MetricServer(id, try await api.call(.get, Self.metrics + [id])))
        }
        return servers
    }

    /// Proxmox tries it first, and keeps nothing when nobody answers.
    ///
    /// - Parameter token: of InfluxDB, over HTTP. Empty when it asks for none.
    public func add(_ server: MetricServer, token: String) async throws(ProxmoxError) {
        var parameters = server.options(with: token).creation
        parameters["type"] = server.type
        try await api.call(.post, Self.metrics + [server.id], parameters)
    }

    /// - Parameter token: empty to leave the one there is.
    public func change(_ server: MetricServer, to new: MetricServer, token: String) async throws(ProxmoxError) {
        var change = new.options(with: token).change(from: server.options(), listingRemovals: true)
        if change.isEmpty { return }
        // Proxmox asks for these two every time, changed or not.
        (change["server"], change["port"]) = (new.server, String(new.port))
        try await api.call(.put, Self.metrics + [server.id], change)
    }

    public func remove(_ server: MetricServer) async throws(ProxmoxError) { try await api.call(.delete, Self.metrics + [server.id]) }

    private static let metrics = ["cluster", "metrics", "server"]
}

extension MetricServer {
    init(_ id: String, _ entry: Payload) throws(ProxmoxError) {
        func text(_ name: String) throws(ProxmoxError) -> String { try entry[name].decodeIfPresent() ?? "" }
        let type: String = try entry["type"].decode()
        let kind: Kind
        switch type {
        case "influxdb":
            var influx = Influx()
            // What Proxmox does when nothing is said.
            influx.transport = Influx.Transport(rawValue: try text("influxdbproto")) ?? .udp
            (influx.organisation, influx.bucket, influx.prefix) = (try text("organization"), try text("bucket"), try text("api-path-prefix"))
            (influx.checksCertificate, influx.requestSize) = (try entry["verify-certificate"].decodeIfPresent() ?? true, try entry["max-body-size"].decodeIfPresent())
            kind = .influx(influx)
        case "graphite":
            var graphite = Graphite()
            (graphite.isTCP, graphite.path) = (try text("proto") == "tcp", try text("path"))
            kind = .graphite(graphite)
        default: kind = .other(type)
        }
        self.init(id, server: try entry["server"].decode(), port: try entry["port"].decode(), kind: kind)
        isOn = try entry["disable"].decodeIfPresent() != true
        (packetSize, patience) = (try entry["mtu"].decodeIfPresent(), try entry["timeout"].decodeIfPresent())
    }

    func options(with token: String = "") -> NotificationOptions {
        var options = NotificationOptions()
        options.set("server", server)
        options.set("port", String(port))
        options.set("disable", isOn ? nil : "1")
        options.set("mtu", packetSize.map(String.init))
        options.set("timeout", patience.map(String.init))
        switch kind {
        case .influx(let influx):
            options.set("influxdbproto", influx.transport.rawValue)
            options.set("organization", influx.organisation)
            options.set("bucket", influx.bucket)
            options.set("api-path-prefix", influx.prefix)
            options.set("verify-certificate", influx.checksCertificate ? nil : "0")
            options.set("max-body-size", influx.requestSize.map(String.init))
            if influx.transport != .udp { options.keep("token", token) }
        case .graphite(let graphite):
            options.set("proto", graphite.isTCP ? "tcp" : "udp")
            options.set("path", graphite.path)
        case .other: break
        }
        return options
    }
}
