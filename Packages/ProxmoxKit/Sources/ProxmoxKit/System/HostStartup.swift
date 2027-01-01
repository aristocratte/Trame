/// What a host does as it starts, how it is woken up, and when it takes memory back. Goes back with a change, so that Proxmox refuses it if it has been changed since.
public struct HostStartup: Hashable, Sendable {
    /// Before the first machine starts: a storage on the network may need more time than the host.
    public var delay: Duration
    /// The address of the network card that listens while the host is off: `bc:24:11:aa:bb:cc`. Empty when nobody can wake it.
    public var wakeAddress: String
    /// What sends the call, on the host that is on: `vmbr0`. Empty for the way out.
    public var wakeInterface: String
    /// Whom it is sent to: `192.168.1.255`. Empty for everybody.
    public var wakeBroadcast: String
    /// The share of the memory of the host, in percent, past which machines give some of theirs back.
    public var memoryTarget: Int
    let digest: String?

    public static let usualMemoryTarget = 80

    public init(delay: Duration = .zero, wakeAddress: String = "", wakeInterface: String = "", wakeBroadcast: String = "", memoryTarget: Int = usualMemoryTarget, digest: String? = nil) {
        (self.delay, self.wakeAddress, self.wakeInterface, self.wakeBroadcast, self.memoryTarget, self.digest) = (delay, wakeAddress, wakeInterface, wakeBroadcast, memoryTarget, digest)
    }
}

extension ProxmoxClient {
    public func startup(of node: Node.ID) async throws(ProxmoxError) -> HostStartup {
        let answer = try await api.call(.get, ["nodes", node, "config"])
        let wake = Fields(try answer["wakeonlan"].decodeIfPresent() ?? "")
        return HostStartup(
            delay: try answer["startall-onboot-delay"].decodeIfPresent() ?? .zero, wakeAddress: wake["mac"] ?? wake.main ?? "", wakeInterface: wake["bind-interface"] ?? "",
            wakeBroadcast: wake["broadcast-address"] ?? "", memoryTarget: try answer["ballooning-target"].decodeIfPresent() ?? HostStartup.usualMemoryTarget, digest: try answer["digest"].decodeIfPresent()
        )
    }

    public func set(_ startup: HostStartup, of node: Node.ID) async throws(ProxmoxError) {
        var wake = Fields("")
        if !startup.wakeAddress.isEmpty {
            wake["mac"] = startup.wakeAddress
            if !startup.wakeInterface.isEmpty { wake["bind-interface"] = startup.wakeInterface }
            if !startup.wakeBroadcast.isEmpty { wake["broadcast-address"] = startup.wakeBroadcast }
        }
        let options = [
            ("startall-onboot-delay", startup.delay == .zero ? nil : String(startup.delay.components.seconds)), ("wakeonlan", wake.isEmpty ? nil : wake.text),
            ("ballooning-target", startup.memoryTarget == HostStartup.usualMemoryTarget ? nil : String(startup.memoryTarget)),
        ]
        var parameters: Parameters = [:]
        for (name, value) in options { parameters[name] = value }
        let usual = options.filter { $0.1 == nil }.map(\.0)
        parameters["delete"] = usual.isEmpty ? nil : usual.joined(separator: ",")
        parameters["digest"] = startup.digest
        try await api.call(.put, ["nodes", node, "config"], parameters)
    }
}
