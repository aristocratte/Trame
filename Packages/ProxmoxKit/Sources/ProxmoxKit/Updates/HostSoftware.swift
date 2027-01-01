/// The versions of what Proxmox is made of, on one host.
public struct HostSoftware: Hashable, Sendable {
    public let components: [Component]
    /// The one it has started with: `6.8.12-4-pve`.
    public let runningKernel: String?

    public struct Component: Hashable, Sendable, Identifiable {
        /// `pve-qemu-kvm`
        public let name: String
        /// `nil` when it should be there and is not.
        public let version: DebianVersion?
        /// What runs at this moment, for the two that say it.
        public let running: String?

        public var id: String { name }

        public init(name: String, version: DebianVersion?, running: String? = nil) { (self.name, self.version, self.running) = (name, version, running) }
    }

    public init(components: [Component], runningKernel: String?) { (self.components, self.runningKernel) = (components, runningKernel) }

    /// The newest kernel, when it is installed and the host still runs an older one: `6.8.12-43-pve`.
    public var waitingKernel: String? {
        let installed = components.compactMap { component -> String? in
            component.version == nil ? nil : component.name.wholeMatch(of: /(?:pve|proxmox)-kernel-([0-9]+\.[0-9]+\.[0-9]+-[0-9]+-pve)(?:-signed)?/).map { String($0.1) }
        }
        guard let runningKernel, let newest = installed.max(by: { DebianVersion($0) < DebianVersion($1) }), DebianVersion(runningKernel) < DebianVersion(newest) else { return nil }
        return newest
    }

    /// As people paste it when they ask for help: `pve-manager: 8.4.21 (running version: 8.4.21/2606ac850d46da29)`.
    public var report: String {
        components.map { component in
            let note = component.running.map { component.name == "proxmox-ve" ? " (running kernel: \($0))" : " (running version: \($0))" } ?? ""
            return "\(component.name): \(component.version?.text ?? "not correctly installed")\(note)"
        }.joined(separator: "\n")
    }
}

extension ProxmoxClient {
    public func software(of node: Node.ID) async throws(ProxmoxError) -> HostSoftware {
        let entries = try await api.call(.get, ["nodes", node, "apt", "versions"]).elements()
        var kernel: String?
        let components = try entries.map { entry throws(ProxmoxError) in
            let (runningKernel, runningVersion): (String?, String?) = (try entry["RunningKernel"].decodeIfPresent(), try entry["ManagerVersion"].decodeIfPresent())
            if let runningKernel { kernel = runningKernel }
            let isInstalled = try entry["CurrentState"].decodeIfPresent() == "Installed"
            // `Version` is what could be installed.
            return HostSoftware.Component(
                name: try entry["Package"].decode(), version: isInstalled ? (try entry["OldVersion"].decodeIfPresent()).map(DebianVersion.init) : nil,
                running: runningKernel ?? runningVersion
            )
        }
        return HostSoftware(components: components, runningKernel: kernel)
    }
}
