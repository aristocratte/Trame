import CoreGraphics
import Foundation
import Observation

/// The screen of another machine over VNC (RFB 3.8), with its keyboard and its pointer.
@MainActor @Observable
public final class RemoteScreen {
    public enum State: Equatable, Sendable {
        case connecting
        case live
        /// `nil` when the machine hung up normally.
        case ended(String?)
    }

    public private(set) var state = State.connecting
    /// In pixels of the machine. `nil` until it says.
    public private(set) var size: CGSize?
    /// Which keyboard the machine has to be spoken to with. Can change at any time.
    public var keyboard = RemoteKeyboard.likeThisMac { didSet { hands?.kind = keyboard } }

    /// For a machine without a tablet: a click keeps the pointer inside, because only how far it goes can be told.
    ///
    /// Proxmox gives a tablet to all but those with `tablet: 0` or a display made for SPICE. It is not worth it for the others, that seem to have none
    /// as long as nothing in them uses a pointer: a click in a text console would swallow the one of this Mac.
    public var mayHoldPointer = false
    /// The pointer of this Mac stays inside. ⌃⌥ gives it back.
    public internal(set) var holdsPointer = false

    /// The last one received. It stays when the conversation is over.
    private(set) var picture: Picture?
    private(set) var pointer: PointerShape?
    /// `nil` when there is nobody to hear.
    private(set) var hands: Hands?
    /// The conversation that counts. One that was given up can still be ending when the next one starts.
    @ObservationIgnored private var current: Outbox?
    /// The views in which somebody can see it now.
    @ObservationIgnored private var views: Set<ObjectIdentifier> = []

    public init() {}

    /// Holds the conversation until the line ends or the task is cancelled.
    ///
    /// An error of the line ends up in `state` with its `localizedDescription`: it has to be one a person can read.
    public func run(output: AsyncThrowingStream<Data, any Error>, password: String, send: @escaping @Sendable (Data) async throws -> Void) async {
        hands?.stopTyping()
        (state, size, picture, pointer, hands) = (.connecting, nil, nil, nil, nil)
        let outbox = Outbox(), stage = Stage()
        current = outbox
        outbox.watch(!views.isEmpty)
        let watching = Task { for await _ in stage.changes { show(stage.take(), outbox) } }
        let fault: (any Error)?
        do {
            let conversation = try Conversation(output: output, password: password, outbox: outbox, stage: stage)
            try await withThrowingTaskGroup(of: Void.self) { group in
                group.addTask { try await conversation.hold() }
                group.addTask { try await outbox.breakSilence(every: .seconds(240)) }
                group.addTask {
                    do { try await outbox.deliver(with: send) } catch {
                        // A machine that hangs up stops hearing a little before that is known: what comes in says it better.
                        try await Task.sleep(for: .seconds(1))
                        throw error
                    }
                }
                defer { group.cancelAll() }
                try await group.next()
            }
            fault = nil
        } catch { fault = error }

        watching.cancel()
        guard current === outbox else { return }
        show(stage.take(), outbox)
        hands?.stopTyping()
        hands = nil
        state = .ended(Task.isCancelled ? nil : reason(of: fault))
    }

    /// Presses keys together, then lets go of them: Ctrl, Alt and Delete.
    public func press(_ keys: [RemoteKey]) { hands?.pressTogether(keys) }

    /// Types a text as if it came from the keyboard: how to paste into a login screen. Thirty characters go in a second.
    public func type(_ text: String) { hands?.type(text) }

    /// Whether a text is still being typed. What the person presses meanwhile comes after it.
    public var isTyping: Bool { hands?.isTyping ?? false }
    public func stopTyping() { hands?.stopTyping() }

    /// Told by each view when it comes on show, and when it no longer is.
    func look(_ isSeen: Bool, from view: ObjectIdentifier) {
        let wasSeen = !views.isEmpty
        if isSeen { views.insert(view) } else { views.remove(view) }
        guard wasSeen == views.isEmpty else { return }
        current?.watch(!wasSeen)
        if !wasSeen { hands?.wake() }
    }

    private func show(_ scene: Stage.Scene, _ outbox: Outbox) {
        guard current === outbox else { return }
        if scene.size != size { size = scene.size }
        if scene.picture != picture { picture = scene.picture }
        if scene.pointer != pointer { pointer = scene.pointer }
        if state == .connecting, scene.size != nil {
            state = .live
            hands = Hands(outbox: outbox)
            hands?.kind = keyboard
        }
        hands?.learn(scene)
    }

    private func reason(of fault: (any Error)?) -> String? {
        switch fault {
        case nil, is CancellationError: nil
        case is Wire.HungUp: state == .connecting ? Fault.hungUpEarly.reason : nil
        case let fault?: fault.localizedDescription
        }
    }
}
