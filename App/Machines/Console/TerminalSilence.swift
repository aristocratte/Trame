import Foundation
import Observation

/// Tells when a terminal that is open looks dead.
///
/// What was written before the line opened is not written again: a login only shows once somebody presses Return. And without a login on its
/// serial port, a machine does not even answer that.
@Observable
final class TerminalSilence {
    nonisolated enum Depth {
        case none
        /// It may well be there.
        case waitingForReturn
        /// Somebody has typed, and nothing came back.
        case deaf
    }

    private(set) var depth = Depth.none

    @ObservationIgnored private var line = CursorLine()
    @ObservationIgnored private var hasTyped = false
    @ObservationIgnored private var hasAnswered = false
    @ObservationIgnored private var isListening = false
    @ObservationIgnored private var last = ContinuousClock.now
    @ObservationIgnored private var watch: Task<Void, Never>?
    private let patience: Duration

    /// - Parameter patience: how long nothing has to happen.
    init(patience: Duration = .seconds(1.5)) { self.patience = patience }

    deinit { watch?.cancel() }

    /// The line has just opened.
    func begin() { wait() }

    /// - Parameter show: hands it to the terminal, which may answer by itself while it reads: nobody has typed that.
    func hear(_ data: Data, _ show: () -> Void = {}) {
        isListening = true
        show()
        isListening = false
        // From the first answer on, there is somebody.
        guard !data.isEmpty, !hasAnswered else { return }
        if hasTyped { hasAnswered = true } else { line.read(data) }
        wait()
    }

    func type() {
        guard !hasAnswered, !isListening else { return }
        hasTyped = true
        wait()
    }

    private func wait() {
        if depth != .none { depth = .none }
        last = .now
        guard watch == nil, !hasAnswered else { return }
        watch = Task { [weak self] in
            while let left = self?.left, left > .zero {
                do { try await Task.sleep(for: left) } catch { return }
            }
            self?.settle()
        }
    }

    /// A machine under load takes its time to answer.
    private var left: Duration { last + (hasTyped ? patience * 3 : patience) - .now }

    private func settle() {
        watch = nil
        depth = hasAnswered || !line.isEmpty ? .none : hasTyped ? .deaf : .waitingForReturn
    }
}
