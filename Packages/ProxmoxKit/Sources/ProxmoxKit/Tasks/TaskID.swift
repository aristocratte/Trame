/// A Proxmox job identifier: `UPID:aris:0029A489:0F29D5D6:6B308956:vzstart:109:root@pam:`
public struct TaskID: Hashable, Sendable {
    public let rawValue: String
    public let node: Node.ID

    public init(parsing upid: String) throws(ProxmoxError) {
        // Node, process, process start, start time, type, subject and user. Only the subject can be empty.
        guard let match = upid.wholeMatch(of: /UPID:([^:\s]+):[0-9A-Fa-f]+:[0-9A-Fa-f]+:[0-9A-Fa-f]+:[^:\s]+:[^:\s]*:[^:\s]+:/) else {
            throw .unexpectedResponse("expected a task identifier, found \"\(upid.prefix(80))\"")
        }
        rawValue = upid
        node = String(match.1)
    }
}
