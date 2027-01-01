import Observation
import ProxmoxKit

/// Something the server keeps and changes at once, without anything to apply: reads it, sends what is asked, and reads it again.
///
/// A change shows before the server has answered, and goes away if it refuses.
@Observable
final class ServerValue<Value: Sendable, Change: Sendable> {
    struct Refusal {
        let reason: String
        let change: Change
    }

    private(set) var reading: Reading<Value> = .pending
    private(set) var refusal: Refusal?

    private struct Request {
        let change: Change
        /// What was on screen when it was made.
        let base: Value
    }

    /// Asked for and not answered yet. Sent one by one, since each counts on those before it.
    private var queue: [Request] = []
    /// Ends once everything asked for has been answered.
    @ObservationIgnored private(set) var sending: Task<Void, Never>?
    /// Tells an answer that was on its way when something changed.
    @ObservationIgnored private var changes = 0

    private let read: @Sendable () async throws(ProxmoxError) -> Value
    private let send: @Sendable (Change, _ base: Value, _ latest: Value) async throws(ProxmoxError) -> Void
    private let apply: @Sendable (Value, Change) -> Value

    /// - Parameter send: is given what was on screen when the change was asked for, then what the server has said last. They differ when
    ///   somebody else has changed something in between.
    init(
        read: @escaping @Sendable () async throws(ProxmoxError) -> Value,
        send: @escaping @Sendable (Change, _ base: Value, _ latest: Value) async throws(ProxmoxError) -> Void,
        apply: @escaping @Sendable (Value, Change) -> Value
    ) {
        (self.read, self.send, self.apply) = (read, send, apply)
    }

    /// What it will be once the server has answered.
    var value: Value? { reading.value.map { queue.map(\.change).reduce($0, apply) } }

    func load() async {
        let before = changes
        let answer: Reading<Value>
        do { answer = .ready(try await read()) } catch { answer = .failed(error.explanation) }
        guard !Task.isCancelled, before == changes else { return }
        reading = answer
    }

    func ask(_ changes: [Change]) {
        guard var base = value else { return }
        refusal = nil
        for change in changes {
            queue.append(Request(change: change, base: base))
            base = apply(base, change)
        }
        if sending == nil { sending = Task { await sendQueue() } }
    }

    func dismissRefusal() { refusal = nil }

    private func sendQueue() async {
        while let request = queue.first, let latest = reading.value {
            changes += 1
            do throws(ProxmoxError) {
                try await send(request.change, request.base, latest)
                let value = try await read()
                // Both at once, or the change would count twice.
                reading = .ready(value)
                queue.removeFirst()
            } catch {
                refusal = Refusal(reason: error.explanation, change: request.change)
                // The ones after it counted on it.
                queue = []
                await load()
            }
        }
        sending = nil
    }
}
