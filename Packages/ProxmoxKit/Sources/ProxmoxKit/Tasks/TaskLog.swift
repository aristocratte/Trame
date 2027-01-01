extension ProxmoxClient {
    /// What a job has written so far, line by line.
    public func log(of task: TaskID) async throws(ProxmoxError) -> [String] {
        let lines = try await api.call(.get, ["nodes", task.node, "tasks", task.rawValue, "log"], ["limit": "5000"]).elements()
            .map { line throws(ProxmoxError) in try line["t"].decodeIfPresent() ?? "" }
        // What Proxmox says of an empty log.
        return lines == ["no content"] ? [] : lines
    }
}
