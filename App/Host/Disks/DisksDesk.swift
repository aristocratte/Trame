import Observation
import ProxmoxKit
import SwiftUI

/// The disks of one host, and what is made of them.
@Observable
final class DisksDesk {
    private(set) var disks: Reading<[HostDisk]> = .pending
    private(set) var pools: Reading<[DiskPool]> = .pending
    /// What is being done to them: `Création de tank`.
    private(set) var work: String?
    var refusal: String?
    private let (session, node): (ServerSession, Node.ID)

    init(_ session: ServerSession, node: Node.ID) { (self.session, self.node) = (session, node) }

    func load() async {
        let link = session.link.parts.disks
        async let disks = Self.read { [node] () async throws(ProxmoxError) in try await link.physicalDisks(of: node) }
        async let pools = Self.read { [node] () async throws(ProxmoxError) in try await link.diskPools(of: node) }
        let readings = await (disks, pools)
        if !Task.isCancelled { (self.disks, self.pools) = readings }
    }

    private nonisolated static func read<Value>(_ request: @Sendable () async throws(ProxmoxError) -> Value) async -> Reading<Value> {
        do { return .ready(try await request()) } catch { return .failed(error.explanation) }
    }

    /// Starts something that takes a while, and follows it to its end.
    func follow(_ title: String, _ begin: @escaping (any HostDisksLink, Node.ID) async throws(ProxmoxError) -> TaskID) {
        guard work == nil else { return }
        (work, refusal) = (title, nil)
        Task {
            do throws(ProxmoxError) { try await session.end(of: begin(session.link.parts.disks, node)) } catch { refusal = "\(title)\u{00A0}: \(error.explanation)" }
            work = nil
            await load()
            await session.refresh()
        }
    }
}
