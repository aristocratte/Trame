import Foundation

/// What can be seen inside a machine that is on.
public struct GuestReport: Hashable, Sendable {
    /// `Debian GNU/Linux 13 (trixie)`
    public var system: String?
    /// `6.12.57+deb13-cloud-amd64`
    public var kernel: String?
    /// The shortest path first.
    public var fileSystems: [FileSystem] = []
    /// Who is logged in, the first to have come first.
    public var sessions: [Session] = []
    /// Of a container.
    public var swap: Usage?

    public struct FileSystem: Hashable, Sendable, Identifiable {
        /// `/`, `/boot/efi`, `C:\`
        public let path: String
        /// `ext4`
        public let kind: String
        public let usage: Usage

        public var id: String { path }

        public init(path: String, kind: String, usage: Usage) {
            (self.path, self.kind, self.usage) = (path, kind, usage)
        }
    }

    public struct Session: Hashable, Sendable, Identifiable {
        public let user: String
        public let since: Date

        public var id: String { user }

        public init(user: String, since: Date) { (self.user, self.since) = (user, since) }
    }

    public init() {}
}

extension ProxmoxClient {
    /// `nil` when nobody inside answers: a virtual machine only says something through its guest agent.
    public func guestReport(of machine: Machine) async throws(ProxmoxError) -> GuestReport? {
        guard case .running = machine.state else { return nil }
        var report = GuestReport()
        switch machine.kind {
        case .container:
            let status = try await api.call(.get, machine.path + ["status", "current"])
            if let total: Int64 = try status["maxswap"].decodeIfPresent(), total > 0 {
                report.swap = Usage(used: try status["swap"].decodeIfPresent() ?? 0, total: total)
            }

        case .virtualMachine:
            do throws(ProxmoxError) {
                let system = try await askAgent(of: machine, to: "get-osinfo")
                report.system = try (system["pretty-name"].isAbsent ? system["name"] : system["pretty-name"]).decodeIfPresent()
                report.kernel = try system["kernel-release"].decodeIfPresent()
                report.fileSystems = try Self.fileSystems(in: await askAgent(of: machine, to: "get-fsinfo"))
                report.sessions = try Self.sessions(in: await askAgent(of: machine, to: "get-users"))
            } catch .rejected, .forbidden {
                // No agent, or no right to question it.
                return nil
            }
        }
        return report
    }

    /// Absent when the agent does not know the command: it puts an error in the result then.
    func askAgent(of machine: Machine, to command: String) async throws(ProxmoxError) -> Payload {
        let result = try await api.call(.get, machine.path + ["agent", command])["result"]
        return result["error"].isAbsent ? result : Payload(path: result.path, value: .null)
    }

    private static func fileSystems(in answer: Payload) throws(ProxmoxError) -> [GuestReport.FileSystem] {
        if answer.isAbsent { return [] }
        var found: [String: GuestReport.FileSystem] = [:]
        for entry in try answer.elements() {
            let kind: String = try entry["type"].decodeIfPresent() ?? ""
            guard !readOnly.contains(kind.lowercased()), let used: Int64 = try entry["used-bytes"].decodeIfPresent(),
                  let total: Int64 = try entry["total-bytes"].decodeIfPresent(), total > 0 else { continue }
            let path: String = try entry["mountpoint"].decode()
            // One that is mounted in several places is listed as many times.
            let device: String = try entry["name"].decodeIfPresent() ?? path
            if let known = found[device], known.path.count <= path.count { continue }
            found[device] = GuestReport.FileSystem(path: path, kind: kind, usage: Usage(used: used, total: total))
        }
        return found.values.sorted { ($0.path.count, $0.path) < ($1.path.count, $1.path) }
    }

    /// Discs, and the images Ubuntu keeps its applications in: always full, and nothing to do about it.
    private static let readOnly: Set = ["squashfs", "iso9660", "udf", "cdfs", "erofs"]

    private static func sessions(in answer: Payload) throws(ProxmoxError) -> [GuestReport.Session] {
        if answer.isAbsent { return [] }
        return try answer.elements().map { entry throws(ProxmoxError) in
            GuestReport.Session(user: try entry["user"].decode(), since: try entry["login-time"].decode())
        }.sorted { ($0.since, $0.user) < ($1.since, $1.user) }
    }
}
