import Foundation
import Observation
import ProxmoxKit
import RemoteScreenKit
import TerminalKit

/// One conversation with a machine, from the moment it is asked for to its end. The next one starts from nothing.
@Observable
final class ConsoleCall {
    /// What the machine shows. It stays after the end, to be read.
    enum Face {
        case terminal(Terminal, TerminalSilence)
        case screen(RemoteScreen)
    }

    nonisolated enum Stage: Hashable {
        case connecting, live
        case ended(Ending)
    }

    nonisolated enum Ending: Hashable {
        /// Somebody has left the session, or the machine has turned itself off.
        case hungUp
        /// The line broke. With the reason.
        case broken(String)
        /// It never opened.
        case refused(String)
        /// It never opened, for want of a right. In Proxmox's own words.
        case forbidden(String)
    }

    let face: Face
    private var hasAnswered = false
    private var ending: Ending?
    @ObservationIgnored private var conversation: Task<Void, Never>?

    var stage: Stage {
        if let ending { return .ended(ending) }
        return switch face {
        case .terminal: hasAnswered ? .live : .connecting
        // There is more to agree upon before it shows anything.
        case .screen(let screen): screen.state == .live ? .live : .connecting
        }
    }

    var kind: ConsoleKind {
        switch face {
        case .terminal: .terminal
        case .screen: .screen
        }
    }

    /// Whether there has been something to see.
    var hasShown: Bool {
        if case .screen(let screen) = face { screen.size != nil } else { hasAnswered }
    }

    /// - Parameter open: opens the line.
    init(terminal open: @escaping () async throws(ProxmoxError) -> any TerminalLine) {
        let (terminal, silence) = (Terminal(), TerminalSilence())
        face = .terminal(terminal, silence)
        let (typed, keyboard) = AsyncStream.makeStream(of: Data.self)
        // Of all the sizes a window goes through while it is pulled, only the last one matters.
        let (sizes, frame) = AsyncStream.makeStream(of: Grid.self, bufferingPolicy: .bufferingNewest(1))
        terminal.onInput = { data in
            silence.type()
            keyboard.yield(data)
        }
        terminal.onResize = { frame.yield(Grid(columns: $0, rows: $1)) }

        conversation = Task { [weak self] in
            do {
                let line = try await open()
                defer { line.close() }
                self?.hasAnswered = true
                silence.begin()
                async let _ = Self.pass(typed) { try await line.type($0) }
                async let _ = Self.pass(sizes) { try await line.resize(columns: $0.columns, rows: $0.rows) }
                try await Self.listen(to: line.output) { part in silence.hear(part) { terminal.feed(part) } }
                self?.ending = .hungUp
            } catch {
                self?.end(with: error)
            }
        }
    }

    /// - Parameter open: opens the line.
    init(screen open: @escaping () async throws(ProxmoxError) -> any ScreenLine) {
        let screen = RemoteScreen()
        face = .screen(screen)
        conversation = Task { [weak self] in
            do {
                let line = try await open()
                defer { line.close() }
                await screen.run(output: line.output.readable(), password: line.password) { try await line.send($0) }
                guard let self else { return }
                if case .ended(let reason?) = screen.state { ending = hasShown ? .broken(reason) : .refused(reason) } else { ending = .hungUp }
            } catch {
                self?.end(with: error)
            }
        }
    }

    deinit { conversation?.cancel() }

    func hangUp() { conversation?.cancel() }

    private func end(with error: any Error) {
        ending = switch error as? ProxmoxError {
        case .forbidden(let message) where !hasShown: .forbidden(message)
        case let known?: hasShown ? .broken(known.consoleExplanation) : .refused(known.consoleExplanation)
        case nil: .broken(error.localizedDescription)
        }
    }

    private struct Grid: Sendable {
        let columns: Int
        let rows: Int
    }

    /// Hands over what a machine says in portions a window can bear, until it hangs up.
    ///
    /// One that never stops talking leaves the window some time to draw, and to hear that somebody has had enough.
    private static func listen(to output: AsyncThrowingStream<Data, any Error>, _ hear: (Data) -> Void) async throws {
        var rest = ContinuousClock.now + .milliseconds(8)
        for try await data in output {
            for start in stride(from: data.startIndex, to: data.endIndex, by: 1 << 14) {
                hear(data[start..<min(start + 1 << 14, data.endIndex)])
                guard ContinuousClock.now > rest else { continue }
                try await Task.sleep(for: .milliseconds(3))
                rest = .now + .milliseconds(8)
            }
        }
    }

    /// Up to the first thing that does not go through: a broken line says so at its other end.
    private static func pass<Item: Sendable>(_ items: AsyncStream<Item>, to send: (Item) async throws -> Void) async {
        for await item in items {
            do { try await send(item) } catch { return }
        }
    }
}

extension ConsoleCall {
    convenience init(_ kind: ConsoleKind, to machine: Machine, over link: any ServerLink) {
        switch kind {
        case .terminal: self.init(terminal: { () async throws(ProxmoxError) in try await link.terminal(of: machine) })
        case .screen: self.init(screen: { () async throws(ProxmoxError) in try await link.screen(of: machine) })
        }
    }
}
