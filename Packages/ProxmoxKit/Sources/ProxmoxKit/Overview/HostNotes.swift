/// What somebody wrote about a host. Goes back with a change, so that Proxmox refuses it if it has been written elsewhere since.
public struct HostNotes: Hashable, Sendable {
    /// Markdown.
    public let text: String
    let digest: String

    public init(text: String, digest: String = "") {
        self.text = text
        self.digest = digest
    }
}

extension ProxmoxClient {
    public func notes(of node: Node.ID) async throws(ProxmoxError) -> HostNotes {
        let answer = try await api.call(.get, ["nodes", node, "config"])
        let text: String = try answer["description"].decodeIfPresent() ?? ""
        // Proxmox ends them with a new line, which nobody typed.
        return HostNotes(text: text.hasSuffix("\n") ? String(text.dropLast()) : text, digest: try answer["digest"].decodeIfPresent() ?? "")
    }

    /// - Parameter known: as they were read before they were changed.
    public func write(notes: String, of node: Node.ID, over known: HostNotes) async throws(ProxmoxError) {
        var parameters: Parameters = notes.isEmpty ? ["delete": "description"] : ["description": notes]
        parameters["digest"] = known.digest.isEmpty ? nil : known.digest
        try await api.call(.put, ["nodes", node, "config"], parameters)
    }

    /// Those that no scheduled backup takes.
    public func machinesWithoutBackupJob() async throws(ProxmoxError) -> Set<Machine.ID> {
        Set(try await api.call(.get, ["cluster", "backup-info", "not-backed-up"]).elements().map { entry throws(ProxmoxError) -> Machine.ID in
            try entry["vmid"].decode()
        })
    }
}
