/// A role somebody has on something.
public struct AccessGrant: Hashable, Sendable, Identifiable {
    /// What it is about: `/vms/110`, or something above it, `/vms`, `/`, `/pool/lab`.
    public let path: String
    public let holder: AccessHolder
    /// `PVEVMAdmin`
    public let role: String
    /// Also holds for everything under the path.
    public let reachesBelow: Bool

    public var id: String { "\(path) \(holder) \(role)" }

    public init(path: String, holder: AccessHolder, role: String, reachesBelow: Bool) {
        self.path = path
        self.holder = holder
        self.role = role
        self.reachesBelow = reachesBelow
    }

    /// Given on the machine itself rather than on something above it.
    public func isOwn(to machine: Machine) -> Bool { path == machine.accessPath }
}

public enum AccessHolder: Hashable, Sendable {
    /// `root@pam`
    case user(String)
    case group(String)
    /// `root@pam!trame`
    case token(String)

    public var name: String {
        switch self {
        case .user(let name), .group(let name), .token(let name): name
        }
    }

    /// The account it is, or belongs to: `root@pam` for `root@pam!trame`. `nil` for a group.
    public var account: String? {
        switch self {
        case .user(let name): name
        case .group: nil
        // Neither a realm nor the name of a token can hold a `!`: the last one is the separator.
        case .token(let name): name.lastIndex(of: "!").map { String(name[..<$0]) }
        }
    }
}

extension ProxmoxClient {
    /// All that has been granted on the server. `root@pam` is never there: it can do everything anyway.
    func grants() async throws(ProxmoxError) -> [AccessGrant] {
        // Proxmox leaves out what the account may not see without a word, and "nobody has access" would be a lie.
        let rights = try await api.call(.get, ["access", "permissions"])
        let changesAll: Bool = try rights["/"]["Permissions.Modify"].decodeIfPresent() ?? false
        guard changesAll || !rights["/access"]["Sys.Audit"].isAbsent else { throw .forbidden("Permission check failed (/access, Sys.Audit)") }

        return try await api.call(.get, ["access", "acl"]).elements().map(AccessGrant.init(entry:))
    }

    /// The machine's own, then those it gets from above.
    public func grants(on machine: Machine) async throws(ProxmoxError) -> [AccessGrant] {
        try await grants().reaching(machine, in: try await pool(of: machine))
    }

    /// Replaces, on this machine, whatever the holder gets from above.
    public func give(_ role: String, to holder: AccessHolder, on machine: Machine) async throws(ProxmoxError) {
        try await give(AccessGrant(path: machine.accessPath, holder: holder, role: role, reachesBelow: true))
    }

    /// Replaces, there and below, whatever the holder gets from above.
    func give(_ grant: AccessGrant) async throws(ProxmoxError) {
        var parameters = grant.parameters
        if !grant.reachesBelow { parameters["propagate"] = "0" }
        try await api.call(.put, ["access", "acl"], parameters)
    }

    public func revoke(_ grant: AccessGrant) async throws(ProxmoxError) {
        var parameters = grant.parameters
        parameters["delete"] = "1"
        try await api.call(.put, ["access", "acl"], parameters)
    }

    private func pool(of machine: Machine) async throws(ProxmoxError) -> String? {
        try await api.call(.get, ["cluster", "resources"], ["type": "vm"]).elements()
            .first { Int(loose: $0["vmid"].value) == machine.id }?["pool"].decodeIfPresent()
    }
}

extension Machine {
    fileprivate var accessPath: String { "/vms/\(id)" }
}

extension [AccessGrant] {
    /// Rights come down to a machine by two ways, its place among the machines and its pool. On each, what a holder has nearest to the
    /// machine replaces what the same holder has further up.
    fileprivate func reaching(_ machine: Machine, in pool: String?) -> [AccessGrant] {
        var found: [AccessGrant] = []
        for end in [machine.accessPath, pool.map { "/pool/\($0)" }].compactMap(\.self) {
            var settled: Set<AccessHolder> = []
            for path in AccessGrant.wayUp(from: end) {
                let here = filter { $0.path == path && ($0.reachesBelow || path == end) && !settled.contains($0.holder) }
                settled.formUnion(here.map(\.holder))
                found += here.sorted { ($0.holder.name, $0.role) < ($1.holder.name, $1.role) }.filter { !found.contains($0) }
            }
        }
        return found
    }
}

extension AccessGrant {
    /// `/vms/109`, `/vms`, `/`
    static func wayUp(from path: String) -> [String] {
        let steps = path.split(separator: "/")
        return (0...steps.count).reversed().map { "/" + steps.prefix($0).joined(separator: "/") }
    }

    fileprivate init(entry: Payload) throws(ProxmoxError) {
        let (type, name): (String, String) = (try entry["type"].decode(), try entry["ugid"].decode())
        let holder: AccessHolder = switch type {
        case "user": .user(name)
        case "group": .group(name)
        case "token": .token(name)
        default: throw .unexpectedResponse("\(entry.path).type: unknown holder \"\(type)\"")
        }
        self.init(path: try entry["path"].decode(), holder: holder, role: try entry["roleid"].decode(), reachesBelow: try entry["propagate"].decodeIfPresent() ?? true)
    }

    /// What names it in a change.
    fileprivate var parameters: Parameters { ["path": path, "roles": role, holder.parameter: holder.name] }
}

extension AccessHolder {
    fileprivate var parameter: String {
        switch self {
        case .user: "users"
        case .group: "groups"
        case .token: "tokens"
        }
    }
}
