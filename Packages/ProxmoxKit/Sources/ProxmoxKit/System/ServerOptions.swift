import Foundation

/// What holds for the whole server, and for all of them when there are several.
///
/// Keeps what it does not know as Proxmox wrote it.
public struct ServerOptions: Hashable, Sendable {
    /// Each option as Proxmox writes it: `bwlimit` → `clone=51200,restore=102400`. One that is not there is as usual.
    fileprivate var written: [String: String] = [:]

    public init() {}

    /// The layout of keyboards in the consoles: `fr`. `nil` for the one of the machine.
    public var keyboard: String? { get { written["keyboard"] } set { written["keyboard"] = newValue } }
    /// Of the web interface: `fr`. `nil` for the one of the browser.
    public var language: String? { get { written["language"] } set { written["language"] = newValue } }
    /// What the web interface opens a console with: `html5`, `xtermjs`, `vv`.
    public var console: String? { get { written["console"] } set { written["console"] = newValue } }
    /// What downloads go through: `http://proxy.lan:3128`
    public var proxy: String? { get { written["http_proxy"] } set { written["http_proxy"] = newValue } }
    /// Who mails seem to come from.
    public var sender: String? { get { written["email_from"] } set { written["email_from"] = newValue } }
    /// What the addresses of new network cards start with: `BC:24:11`
    public var cardPrefix: String? { get { written["mac_prefix"] } set { written["mac_prefix"] = newValue } }
    /// How many machines are started, stopped or moved at once.
    public var workers: Int? { get { written["max_workers"].flatMap { Int($0) } } set { written["max_workers"] = newValue.map(String.init) } }

    /// The lowest number a new machine is offered.
    public var firstNumber: Int? { get { self["next-id", "lower"].flatMap { Int($0) } } set { self["next-id", "lower"] = newValue.map(String.init) } }
    /// The highest one. Proxmox writes the first that is too high.
    public var lastNumber: Int? { get { self["next-id", "upper"].flatMap { Int($0) }.map { $0 - 1 } } set { self["next-id", "upper"] = newValue.map { String($0 + 1) } } }

    /// The most that is read or written in a second, in KiB. `nil` when nothing holds it back.
    public subscript(limit work: LimitedWork) -> Int? {
        get { self["bwlimit", work.rawValue].flatMap { Int($0) } }
        set { self["bwlimit", work.rawValue] = newValue.map(String.init) }
    }

    /// Whether machines that move from one host to another are encrypted on the way.
    public var encryptsMoves: Bool { get { self["migration", "type"] != "insecure" } set { setWay("migration", type: newValue, network: self["migration", "network"]) } }
    /// The one they take: `10.0.0.0/24`. `nil` for the one the hosts know each other by.
    public var movingNetwork: String? { get { self["migration", "network"] } set { setWay("migration", type: encryptsMoves, network: newValue) } }

    /// What becomes of the machines that are always to run when their host is turned off.
    public var shutdownPolicy: ShutdownPolicy { get { self["ha", "shutdown_policy"].flatMap(ShutdownPolicy.init) ?? .conditional } set { self["ha", "shutdown_policy"] = newValue == .conditional ? nil : newValue.rawValue } }

    /// Whether a machine that is always to run goes where there is the most room, rather than where there are the fewest.
    public var weighsMachines: Bool { get { self["crs", "ha"] == "static" } set { self["crs", "ha"] = newValue ? "static" : nil } }
    /// Whether that is looked at each time it starts.
    public var spreadsAtStart: Bool { get { self["crs", "ha-rebalance-on-start"] == "1" } set { self["crs", "ha-rebalance-on-start"] = newValue ? "1" : nil } }

    /// What security keys know this server as in a browser: a name, `pve.example.com`, `https://pve.example.com:8006`.
    public subscript(securityKeys part: SecurityKeyPart) -> String? { get { self["webauthn", part.rawValue] } set { self["webauthn", part.rawValue] = newValue } }

    public enum SecurityKeyPart: String, CaseIterable, Hashable, Sendable { case name = "rp", domain = "id", address = "origin" }

    /// Shown to whoever is about to sign in to the web interface.
    public var greeting: String {
        get { written["consent-text"].flatMap { Data(base64Encoded: $0) }.flatMap { String(data: $0, encoding: .utf8) } ?? "" }
        set { written["consent-text"] = newValue.isEmpty ? nil : Data(newValue.utf8).base64EncodedString() }
    }

    public enum LimitedWork: String, CaseIterable, Hashable, Sendable {
        case clone, move, restore, migration
        case others = "default"
    }

    public enum ShutdownPolicy: String, CaseIterable, Hashable, Sendable { case conditional, freeze, failover, migrate }

    /// One value inside an option.
    subscript(option: String) -> String? { get { written[option] } set { written[option] = newValue } }

    subscript(option: String, field: String) -> String? {
        get { written[option].flatMap { Fields($0)[field] } }
        set {
            var fields = Fields(written[option] ?? "")
            fields[field] = newValue
            written[option] = fields.isEmpty ? nil : fields.text
        }
    }

    /// Proxmox wants the first to be able to write the second.
    private mutating func setWay(_ option: String, type isSafe: Bool, network: String?) {
        self[option, "type"] = isSafe && network == nil ? nil : isSafe ? "secure" : "insecure"
        self[option, "network"] = network
    }
}

extension ProxmoxClient {
    public func serverOptions() async throws(ProxmoxError) -> ServerOptions {
        var options = ServerOptions()
        for (name, payload) in try await api.call(.get, ["cluster", "options"]).fields where !["digest", "description", "allowed-tags"].contains(name) { options.written[name] = payload.asWritten }
        return options
    }

    /// Only sends what is different.
    /// - Parameter known: as they were read before they were changed.
    public func change(_ options: ServerOptions, from known: ServerOptions) async throws(ProxmoxError) {
        var parameters: Parameters = [:]
        for (name, value) in options.written.sorted(by: { $0.key < $1.key }) where known.written[name] != value { parameters[name] = value }
        let gone = known.written.keys.filter { options.written[$0] == nil }.sorted()
        if !gone.isEmpty { parameters["delete"] = gone.joined(separator: ",") }
        guard !parameters.isEmpty else { return }
        try await api.call(.put, ["cluster", "options"], parameters)
    }
}

extension Payload {
    /// Proxmox takes some options apart before it gives them. This puts them back together as it wants them sent.
    fileprivate var asWritten: String? {
        switch value {
        case .object: fields.compactMap { name, field in field.asWritten.map { "\(name)=\($0)" } }.joined(separator: ",")
        case .array(let values): values.compactMap { String(loose: $0) }.joined(separator: ";")
        case .bool(let flag): flag ? "1" : "0"
        default: isAbsent ? nil : String(loose: value)
        }
    }
}
