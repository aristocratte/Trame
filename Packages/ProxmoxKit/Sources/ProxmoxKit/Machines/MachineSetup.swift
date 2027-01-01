/// How a machine is set up, and what waits for its next start.
public struct MachineSetup: Hashable, Sendable {
    /// What it runs with.
    public let current: Configuration
    /// What it will run with once it has restarted. The same as `current` when nothing waits.
    public let next: Configuration
    /// Goes back with a change: Proxmox then refuses it if somebody else has changed something in between.
    public let digest: String

    public init(current: Configuration, next: Configuration, digest: String) {
        self.current = current
        self.next = next
        self.digest = digest
    }

    /// The options that wait for a restart.
    public var waiting: Set<String> { ConfigurationChange(from: current, to: next).options }
}

extension ProxmoxClient {
    public func setup(of machine: Machine) async throws(ProxmoxError) -> MachineSetup {
        let entries = try await api.call(.get, machine.path + ["pending"])
        var current: [String: String] = [:], next: [String: String] = [:]
        var digest = ""
        for entry in try entries.elements() {
            let key: String = try entry["key"].decode()
            let value = try entry["value"].text
            if key == "digest" {
                digest = value ?? ""
                continue
            }
            // A setting that is only waiting has no value yet.
            current[key] = value
            // `1` for one about to be removed, `2` when its disk goes with it.
            let isLeaving = (try entry["delete"].decodeIfPresent() ?? 0) > 0
            next[key] = isLeaving ? nil : try entry["pending"].text ?? value
        }
        return MachineSetup(current: Configuration(current), next: Configuration(next), digest: digest)
    }

    /// Applies at once, except what a running machine can only take at its next start: see `MachineSetup.next`.
    ///
    /// Taking back a change that waits is a change like another: the option goes back to what it is in `MachineSetup.current`.
    /// - Returns: the task that does it, when Proxmox needs time: creating a disk, for example.
    public func apply(_ change: ConfigurationChange, to machine: Machine, digest: String) async throws(ProxmoxError) -> TaskID? {
        guard !change.isEmpty else { return nil }
        let path = machine.path + ["config"]
        var parameters = change.parameters
        parameters["digest"] = digest

        switch machine.kind {
        case .virtualMachine:
            // The password in use is not known, only that somebody wants it back.
            if parameters["cipassword"]?.isHiddenPassword == true { (parameters["cipassword"], parameters["revert"]) = (nil, "cipassword") }
            // Seconds left to the job before Proxmox answers with it. Most are over by then, and tell at once what went wrong.
            parameters["background_delay"] = "3"
            guard let task: String = try await api.call(.post, path, parameters).decodeIfPresent() else { return nil }
            return try TaskID(parsing: task)

        case .container:
            if !change.removals.isEmpty {
                // There, `delete` leaves a value that waits for a restart, which would come back then. `revert` takes it out, and Proxmox refuses both at once.
                let setup = try await setup(of: machine)
                let waiting = change.removals.filter { setup.current[$0] != setup.next[$0] }
                let replaced = waiting.filter { setup.current[$0] != nil }
                if !replaced.isEmpty {
                    try await api.call(.put, path, ["revert": replaced.listed ?? "", "digest": digest])
                    // It is no longer the same.
                    parameters["digest"] = nil
                }
                parameters["revert"] = waiting.subtracting(replaced).listed
                parameters["delete"] = change.removals.subtracting(waiting).union(replaced).listed
            }
            try await api.call(.put, path, parameters)
            return nil
        }
    }
}

extension Payload {
    /// Unlike elsewhere, an empty text is not nothing: a machine whose `boot` is empty starts from no disk. Proxmox then answers with a space.
    fileprivate var text: String? {
        get throws(ProxmoxError) {
            guard case .string(let text) = value else { return try decodeIfPresent() }
            return text.allSatisfy(\.isWhitespace) ? "" : text
        }
    }
}
