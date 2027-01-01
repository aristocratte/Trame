/// A machine to be made, with all its options at once.
public struct MachineOrder: Hashable, Sendable {
    public let id: Machine.ID
    public let node: Node.ID
    public let base: Base
    /// A disk that does not exist yet is asked for by its size: `rootfs: local-lvm:8`.
    public let configuration: Configuration
    /// Proxmox starts it once it is made, in a task of its own: the one that makes it ends well even when the machine does not start.
    public let startsAfter: Bool

    public enum Base: Hashable, Sendable {
        /// Unpacked from a template, which has to be on a storage of the node.
        case container(template: Volume.ID, access: RootAccess)
        /// What installs its system, if anything, is in one of its drives.
        case virtualMachine
    }

    public init(id: Machine.ID, node: Node.ID, base: Base, configuration: Configuration, startsAfter: Bool) {
        self.id = id
        self.node = node
        self.base = base
        self.configuration = configuration
        self.startsAfter = startsAfter
    }

    public var kind: Machine.Kind {
        switch base {
        case .container: .container
        case .virtualMachine: .virtualMachine
        }
    }
}

/// How root gets into a new container. Proxmox writes it inside, and does not keep it.
public struct RootAccess: Hashable, Sendable {
    /// Proxmox refuses a password with fewer characters.
    public static let shortestPassword = 5

    /// `nil`: nobody enters with a password.
    public let password: String?
    /// One each, as in a `.pub` file.
    public let keys: [String]

    public init(password: String? = nil, keys: [String] = []) {
        // To Proxmox, an empty password is one that is too short.
        self.password = password?.isEmpty == true ? nil : password
        self.keys = keys
    }
}

extension RootAccess: Concealed {
    public var description: String { "root" }
}

extension ProxmoxClient {
    /// Returns once Proxmox has started to make it. If that fails, nothing is left of the machine and its number is free again.
    public func create(_ order: MachineOrder) async throws(ProxmoxError) -> TaskID {
        try TaskID(parsing: await api.call(.post, ["nodes", order.node, order.kind.rawValue], order.parameters).decode())
    }
}

extension MachineOrder {
    var parameters: Parameters {
        var parameters = ConfigurationChange(from: Configuration(), to: configuration).parameters
        parameters["vmid"] = String(id)
        parameters["start"] = startsAfter ? "1" : nil
        switch base {
        case .container(let template, let access):
            parameters["ostemplate"] = template
            // Never part of a change: it is set for good here. Said in both cases, for what goes without saying has changed with version 9.
            parameters["unprivileged"] = configuration[.isUnprivileged] ? "1" : "0"
            parameters["password"] = access.password
            parameters["ssh-public-keys"] = access.keys.isEmpty ? nil : access.keys.joined(separator: "\n")
        case .virtualMachine:
            // Proxmox encrypts a password that changes, not one that comes with a new machine: it would stay readable, and cloud-init would misread some.
            if let password = parameters["cipassword"], !isWindows, password.prefixMatch(of: /\$([156]|2[ay])(\$.+){2}/) == nil {
                parameters["cipassword"] = EncryptedPassword(password).text
            }
        }
        return parameters
    }

    /// `win11`, `w2k8`, `wxp`: no other system begins like that. It has to read the password it is given.
    private var isWindows: Bool { configuration[.system].hasPrefix("w") }
}
