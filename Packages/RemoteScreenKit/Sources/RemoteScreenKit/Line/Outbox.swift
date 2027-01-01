import Foundation
import Synchronization

/// What waits to be said to the machine, in order.
///
/// A pointer that moves faster than the line is said where it is now, not everywhere it has been: a slow line never lags behind the hand.
final class Outbox: Sendable {
    private struct Content {
        var messages: [ClientMessage] = []
        var isWatched = true
        /// Nothing has left since the last time this was looked at.
        var isSilent = true
    }

    private let content = Mutex(Content())
    private let (arrivals, arrival) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))

    /// While nobody looks at the screen, the machine is not asked for what changes on it: the question leaves when somebody comes back, and the answer has it all.
    func watch(_ isWatched: Bool) {
        content.withLock { $0.isWatched = isWatched }
        arrival.yield()
    }

    func post(_ messages: ClientMessage...) { post(messages) }

    func post(_ messages: [ClientMessage]) {
        guard !messages.isEmpty else { return }
        content.withLock { content in
            for message in messages {
                if let last = content.messages.last, let both = last.joined(with: message) {
                    content.messages[content.messages.count - 1] = both
                } else {
                    content.messages.append(message)
                }
            }
        }
        arrival.yield()
    }

    /// Sends one bunch after the other until the task is cancelled.
    func deliver(with send: (Data) async throws -> Void) async throws {
        for await _ in arrivals {
            let bunch = takeAll()
            if !bunch.isEmpty { try await send(Data(bunch.flatMap(\.bytes))) }
        }
    }

    /// Says something at least once in two pauses. Proxmox hangs up after a quarter of an hour without a word, even if somebody is reading a screen where nothing moves.
    func breakSilence(every pause: Duration) async throws {
        while true {
            try await Task.sleep(for: pause)
            let isSilent = content.withLock { content in
                defer { content.isSilent = true }
                return content.isSilent
            }
            if isSilent { post(.stillHere) }
        }
    }

    /// All that can leave now.
    func takeAll() -> [ClientMessage] {
        content.withLock { content in
            let messages = content.messages
            content.messages = content.isWatched ? [] : messages.filter(\.isForWhoLooks)
            let leaving = content.isWatched ? messages : messages.filter { !$0.isForWhoLooks }
            if !leaving.isEmpty { content.isSilent = false }
            return leaving
        }
    }
}
