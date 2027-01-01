/// What can be done to a host as a whole, or to all its machines together.
extension ProxmoxClient {
    /// The machines that start with the server are shut down first, in the order they were given. Nothing answers any more after that.
    public func restart(_ node: Node.ID) async throws(ProxmoxError) {
        try await api.call(.post, ["nodes", node, "status"], ["command": "reboot"])
    }

    public func shutDown(_ node: Node.ID) async throws(ProxmoxError) {
        try await api.call(.post, ["nodes", node, "status"], ["command": "shutdown"])
    }

    /// One after the other, in their order. Even those that do not start with the server.
    public func start(_ machines: [Machine.ID], on node: Node.ID) async throws(ProxmoxError) -> TaskID {
        try TaskID(parsing: await api.call(.post, ["nodes", node, "startall"], ["force": "1", "vms": machines.listed]).decode())
    }

    /// Those that do not answer within three minutes have their power cut, unless told otherwise.
    public func shutDown(_ machines: [Machine.ID], on node: Node.ID, cuttingPower: Bool = true) async throws(ProxmoxError) -> TaskID {
        try TaskID(parsing: await api.call(.post, ["nodes", node, "stopall"], ["force-stop": cuttingPower ? "1" : "0", "vms": machines.listed]).decode())
    }

    /// Wakes a host that is off, through one that is on and on the same network.
    public func wake(_ node: Node.ID) async throws(ProxmoxError) {
        try await api.call(.post, ["nodes", node, "wakeonlan"])
    }
}

extension [Machine.ID] {
    fileprivate var listed: String { map(String.init).joined(separator: ",") }
}
