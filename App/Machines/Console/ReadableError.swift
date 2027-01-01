import Foundation
import ProxmoxKit

/// Why a line broke, for whoever only asks an error for its description.
nonisolated struct ReadableError: LocalizedError {
    let errorDescription: String?

    init(_ error: any Error) { errorDescription = (error as? ProxmoxError)?.consoleExplanation ?? error.localizedDescription }
}

nonisolated extension AsyncThrowingStream where Element: Sendable, Failure == any Error {
    /// The same, with an error a person can read at the end. Nothing waits on the way.
    func readable() -> AsyncThrowingStream {
        AsyncThrowingStream {
            // Each iterator of a stream goes on from where the one before had come.
            var rest = makeAsyncIterator()
            do { return try await rest.next() } catch { throw ReadableError(error) }
        }
    }
}
