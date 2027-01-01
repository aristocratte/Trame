import Observation
import ProxmoxKit
import SwiftUI

/// One thing read from a host, and what is asked about it.
@Observable
final class SystemDesk<Value: Sendable> {
    struct Refusal {
        let reason: String
        /// Opens what was typed again.
        let correct: (() -> Void)?
    }

    private(set) var reading: Reading<Value> = .pending
    /// What is being done: `Arrêt de sshd`.
    private(set) var work: String?
    /// What Proxmox would not do.
    var refusal: Refusal?
    private let session: ServerSession
    private let node: Node.ID
    private let read: @Sendable (any HostSystemLink, Node.ID) async throws(ProxmoxError) -> Value

    init(_ host: Host, read: @escaping @Sendable (any HostSystemLink, Node.ID) async throws(ProxmoxError) -> Value) { (session, node, self.read) = (host.session, host.id, read) }

    func load() async {
        let new = await Reading { [link = session.link.parts.system, node, read] () async throws(ProxmoxError) in try await read(link, node) }
        if Task.isCancelled { return }
        if case .failed(let reason) = new, reading.value != nil, refusal == nil { refusal = Refusal(reason: reason, correct: nil) }
        reading = new.over(reading)
    }

    /// Does something, then reads again.
    /// - Parameters:
    ///   - title: said meanwhile, for what is not immediate.
    ///   - correct: opens what was typed again, when it is not taken.
    func ask(_ title: String? = nil, correct: (() -> Void)? = nil, _ request: @escaping (any HostSystemLink, Node.ID) async throws(ProxmoxError) -> Void) {
        guard work == nil else { return }
        (work, refusal) = (title, nil)
        Task {
            do throws(ProxmoxError) { try await request(session.link.parts.system, node) } catch {
                withAnimation(Motion.state) { refusal = Refusal(reason: [title, error.explanation].compactMap(\.self).joined(separator: "\u{00A0}: "), correct: correct) }
            }
            work = nil
            await load()
        }
    }

    /// Starts a task, and follows it to its end.
    func follow(_ title: String, _ begin: @escaping (any HostSystemLink, Node.ID) async throws(ProxmoxError) -> TaskID) {
        ask(title) { [session] link, node throws(ProxmoxError) in try await session.end(of: begin(link, node)) }
    }
}

/// A block about what a desk has read. What Proxmox has refused shows above it.
struct DeskBlock<Value: Sendable, Content: View, Actions: View>: View {
    let title: String
    let desk: SystemDesk<Value>
    @ViewBuilder let content: (Value) -> Content
    @ViewBuilder let actions: (Value) -> Actions

    var body: some View {
        VStack(spacing: Spacing.block) {
            if let refusal = desk.refusal { RefusalNotice(reason: refusal.reason, correct: refusal.correct.map { correct in { desk.refusal = nil; correct() } }) { desk.refusal = nil } }
            Block(title: title, detail: desk.work.map { "\($0)…" }) {
                ReadingView(reading: desk.reading, content: content)
            } actions: {
                if let value = desk.reading.value { actions(value).disabled(desk.work != nil) }
            }
        }
        .task { await desk.load() }
    }
}
