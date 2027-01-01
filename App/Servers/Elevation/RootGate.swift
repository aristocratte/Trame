import AppKit
import Observation
import ProxmoxKit

/// Root's own way into a server, for the few things Proxmox never lets a token do. It opens with his password, like `sudo`, and closes by itself.
///
/// The password makes a ticket and is forgotten. The ticket is only held here, and only serves for the calls that were refused without it.
@Observable
final class RootGate {
    /// Somebody has to answer before Proxmox is asked again.
    private(set) var question: Question?
    private(set) var isOpen = false

    @ObservationIgnored private var pass: Pass?
    @ObservationIgnored private var waiting: [CheckedContinuation<SignIn.Session?, Never>] = []
    @ObservationIgnored private var closing: Task<Void, Never>?
    private let enter: Enter?
    private let patience: Duration

    typealias Enter = @Sendable (_ password: String) async throws(ProxmoxError) -> RootAnswer

    struct Question: Identifiable {
        let id = UUID()
        /// What Proxmox said when it was asked by the token.
        let refusal: String
    }

    private struct Pass {
        let session: SignIn.Session
        /// Proxmox takes a ticket for two hours.
        let end = ContinuousClock.now + .seconds(110 * 60)
    }

    /// - Parameters:
    ///   - patience: how long it stays open once it no longer serves.
    ///   - enter: `nil` when there is nobody to ask. The refusal then stands.
    init(patience: Duration = .seconds(15 * 60), enter: Enter? = nil) {
        (self.patience, self.enter) = (patience, enter)
    }

    /// The ticket when there is one, or once somebody has typed the password. Several calls refused together ask once.
    func pass(for refusal: String) async -> SignIn.Session? {
        if let pass, pass.end > .now {
            stayOpen()
            return pass.session
        }
        guard enter != nil else { return nil }
        return await withCheckedContinuation { continuation in
            waiting.append(continuation)
            if question == nil { question = Question(refusal: refusal) }
        }
    }

    /// Throws what Proxmox has against the password. `nil` once root is in, or what takes the code of his second factor.
    func open(with password: String) async throws(ProxmoxError) -> RootAnswer.Code? {
        guard let enter else { return nil }
        switch try await enter(password) {
        case .entered(let session):
            admit(session)
            return nil
        case .codeWanted(let confirm): return confirm
        }
    }

    func admit(_ session: SignIn.Session) {
        pass = Pass(session: session)
        isOpen = true
        stayOpen()
        answer(with: session)
    }

    /// Whoever was asked would rather not: what was refused stays refused.
    func giveUp() { answer(with: nil) }

    func close() {
        closing?.cancel()
        (pass, isOpen) = (nil, false)
    }

    private func answer(with session: SignIn.Session?) {
        question = nil
        let waiting = waiting
        self.waiting = []
        for continuation in waiting { continuation.resume(returning: session) }
    }

    private func stayOpen() {
        closing?.cancel()
        closing = Task { [weak self, patience] in
            // Nobody may be in front of the Mac when it wakes up: it closes when it goes to sleep too.
            await withTaskGroup { group in
                group.addTask { try? await Task.sleep(for: patience) }
                group.addTask { for await _ in NSWorkspace.shared.notificationCenter.notifications(named: NSWorkspace.willSleepNotification) { return } }
                await group.next()
                group.cancelAll()
            }
            if !Task.isCancelled { self?.close() }
        }
    }
}

/// What root's password leads to.
nonisolated enum RootAnswer: Sendable {
    typealias Code = @Sendable (_ code: String) async throws(ProxmoxError) -> SignIn.Session

    case entered(SignIn.Session)
    /// He has a second factor. Give the code, and again as long as it is refused.
    case codeWanted(Code)
}
