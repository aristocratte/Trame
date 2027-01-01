import Foundation
import Network
import Security
import Synchronization

/// Bytes in both directions between the Mac and Proxmox, for as long as both want.
///
/// Not a `URLSessionWebSocketTask`, which keeps every message that nobody has asked for yet: a machine that writes one byte at a time filled gigabytes with it.
/// This one reads the network only when somebody asks, and TCP holds back whoever talks too fast.
final class WebSocket: Sendable {
    private enum Phase {
        /// Whoever waits for the connection, if somebody does.
        case opening(CheckedContinuation<Ending?, Never>?)
        case open
        case ended(Ending)
    }

    private enum Ending {
        /// By this side.
        case closed
        case hungUp
        case broken(ProxmoxError)

        /// Why nothing can be sent any more.
        var error: ProxmoxError {
            switch self {
            case .closed: .cancelled
            case .hungUp: .unreachable("The other side has hung up.")
            case .broken(let error): error
            }
        }
    }

    /// What has arrived and nobody has taken yet.
    private struct Inbox {
        var frames = Data()
        var bytes = Data()
        var reader = WebSocketFrameReader()
    }

    private let request: URLRequest
    private let gate: CertificateGate
    private let connection: NWConnection
    private let queue = DispatchQueue(label: "WebSocket")
    private let phase = Mutex(Phase.opening(nil))
    private let inbox = Mutex(Inbox())
    private let reminder = Mutex<Task<Void, any Error>?>(nil)

    init(to address: ServerAddress, behind gate: CertificateGate, asking request: URLRequest) {
        self.request = request
        self.gate = gate
        connection = NWConnection(
            host: NWEndpoint.Host(address.host), port: NWEndpoint.Port(integerLiteral: UInt16(address.port)),
            using: Self.parameters(for: address.host, on: queue, judge: gate.admits)
        )
    }

    /// TLS over TCP to one server. `judge` alone decides whether its certificate will do.
    static func parameters(for host: String, on queue: DispatchQueue, judge: @escaping @Sendable (SecTrust) -> Bool) -> NWParameters {
        let tls = NWProtocolTLS.Options()
        sec_protocol_options_set_verify_block(tls.securityProtocolOptions, { _, chain, answer in
            let chain = sec_trust_copy_ref(chain).takeRetainedValue()
            // Without the name, any site with a valid certificate could pass for this server. macOS puts it there, and promises it nowhere.
            SecTrustSetPolicies(chain, SecPolicyCreateSSL(true, host as CFString))
            answer(judge(chain))
        }, queue)

        let tcp = NWProtocolTCP.Options()
        // A key leaves when it is pressed, not with the next one.
        tcp.noDelay = true
        // Otherwise a line stays silent for ever once the network under it is gone.
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 30
        tcp.keepaliveInterval = 10
        tcp.keepaliveCount = 3
        tcp.connectionDropTime = 30
        return NWParameters(tls: tls, tcp: tcp)
    }

    deinit {
        reminder.withLock { $0?.cancel() }
        connection.cancel()
    }

    /// Connects, then runs the first exchanges. When they fail, last too long or are cancelled, nothing stays open.
    func open(
        within limit: Duration, on clock: any Clock<Duration>,
        _ firstExchanges: () async throws(ProxmoxError) -> Void
    ) async throws(ProxmoxError) {
        let alarm = Task { [weak self] in
            try await clock.sleep(for: limit)
            self?.end(.broken(.unreachable("No answer within \(limit.components.seconds) seconds.")))
        }
        defer { alarm.cancel() }

        let failure: ProxmoxError? = await withTaskCancellationHandler {
            do throws(ProxmoxError) {
                try await connect()
                try await upgrade()
                try await firstExchanges()
                return nil
            } catch {
                end(.broken(error))
                // What made the line end explains more than what failed because of it.
                switch ending {
                case .closed: return .cancelled
                case .broken(let first): return first
                case .hungUp, nil: return error
                }
            }
        } onCancel: {
            close()
        }
        if let failure { throw failure }
    }

    /// Everything that comes, for one reader. The line closes when that reader is cancelled: bytes that nobody takes are of no use.
    var output: AsyncThrowingStream<Data, any Error> {
        let tap = Tap(socket: self)
        return AsyncThrowingStream { try await tap.socket.receive() }
    }

    /// A stream lets go of what feeds it once it is over or its reader is cancelled, even between two readings.
    private final class Tap: Sendable {
        let socket: WebSocket
        init(socket: WebSocket) { self.socket = socket }
        deinit { socket.close() }
    }

    /// What comes next, a byte at least. `nil` once the line is closed, by either side. One task at a time.
    func receive() async throws(ProxmoxError) -> Data? {
        let outcome: Result<Data?, ProxmoxError> = await withTaskCancellationHandler {
            do throws(ProxmoxError) {
                return .success(try await next())
            } catch {
                end(.broken(error))
                return .failure(error)
            }
        } onCancel: {
            close()
        }
        return try outcome.get()
    }

    /// Gives bytes back: they come first when somebody asks again.
    func putBack(_ bytes: Data) {
        // A copy, for a part of a `Data` does not begin at 0, and nobody expects that.
        inbox.withLock { $0.bytes = Data(bytes) + $0.bytes }
    }

    /// Bytes that belong together: nothing slips in between, whoever else is sending.
    func send(_ bytes: Data) async throws(ProxmoxError) {
        try await write(WebSocketFrame.stream(bytes))
    }

    /// Sends something now and then, as long as the line is open. What stands between the Mac and Proxmox often cuts a line that has been quiet for a minute.
    ///
    /// The ping makes Proxmox answer too: a reverse proxy only listens to that side.
    func remind(every pause: Duration, on clock: any Clock<Duration>, with bytes: Data = Data()) {
        let frames = WebSocketFrame.stream(bytes) + WebSocketFrame.encode(.ping)
        let task = Task { [weak self] in
            while true {
                try await clock.sleep(for: pause)
                guard let self else { return }
                try await write(frames)
            }
        }
        reminder.withLock { $0 = task }
    }

    /// Safe at any moment, and more than once.
    func close() {
        if case .open = phase.withLock({ $0 }) {
            // 1000: nothing went wrong.
            connection.send(content: WebSocketFrame.encode(.close, Data([0x03, 0xE8])), completion: .idempotent)
        }
        end(.closed)
    }

    private var ending: Ending? {
        phase.withLock { if case .ended(let ending) = $0 { ending } else { nil } }
    }

    /// Only the first ending counts.
    private func end(_ ending: Ending) {
        let before = phase.withLock { phase in
            let before = phase
            if case .ended = before { return before }
            phase = .ended(ending)
            return before
        }
        if case .ended = before { return }
        reminder.withLock { $0?.cancel() }
        connection.cancel()
        if case .opening(let waiting?) = before { waiting.resume(returning: ending) }
    }
}

extension WebSocket {
    /// Until this returns the certificate has not been accepted, and nothing has been sent.
    private func connect() async throws(ProxmoxError) {
        let ending = await withCheckedContinuation { waiting in
            let ending = phase.withLock { phase -> Ending? in
                if case .ended(let ending) = phase { return ending }
                phase = .opening(waiting)
                return nil
            }
            // A connection that is cancelled before it starts never says so.
            if let ending { return waiting.resume(returning: ending) }
            connection.stateUpdateHandler = { [weak self] in self?.follow($0) }
            connection.start(queue: queue)
        }
        if let ending { throw ending.error }
    }

    private func follow(_ state: NWConnection.State) {
        switch state {
        case .ready:
            connection.stateUpdateHandler = nil
            let waiting = phase.withLock { phase -> CheckedContinuation<Ending?, Never>? in
                guard case .opening(let waiting) = phase else { return nil }
                phase = .opening(nil)
                return waiting
            }
            waiting?.resume(returning: nil)
        // Left alone, a waiting connection tries again when the network changes.
        case .waiting(let error), .failed(let error):
            connection.stateUpdateHandler = nil
            if case .tls = error, let certificate = gate.refused {
                end(.broken(.untrustedCertificate(certificate)))
            } else {
                end(.broken(.unreachable(error.explanation)))
            }
        default: break
        }
    }

    private func upgrade() async throws(ProxmoxError) {
        var handshake = WebSocketHandshake(request)
        try await write(handshake.question)
        while true {
            guard let early = try handshake.read(try await read()) else { continue }
            inbox.withLock { $0.frames = early }
            break
        }
        phase.withLock { if case .opening = $0 { $0 = .open } }
    }

    private func next() async throws(ProxmoxError) -> Data? {
        while true {
            let kept = inbox.withLock { inbox in
                defer { inbox.bytes = Data() }
                return inbox.bytes
            }
            if !kept.isEmpty { return kept }

            switch ending {
            case .closed, .hungUp: return nil
            case .broken(let error): throw error
            case nil: break
            }

            let early = inbox.withLock { inbox in
                defer { inbox.frames = Data() }
                return inbox.frames
            }
            guard let frames = early.isEmpty ? try await read() : early else {
                end(.hungUp)
                continue
            }
            let portion = inbox.withLock { $0.reader.read(frames) }
            switch portion.ending {
            case .goodbye: end(.hungUp)
            case .nonsense: end(.broken(.unexpectedResponse("WebSocket: not a frame")))
            // If it does not get through, the next reading says why.
            case nil: if let ping = portion.ping { try? await write(WebSocketFrame.encode(.pong, ping)) }
            }
            if !portion.payload.isEmpty { return portion.payload }
        }
    }

    /// What the network has, a portion at a time. `nil` when the other side has hung up.
    private func read() async throws(ProxmoxError) -> Data? {
        let (bytes, error) = await withCheckedContinuation { continuation in
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { bytes, _, _, error in
                continuation.resume(returning: (bytes, error))
            }
        }
        if let bytes, !bytes.isEmpty { return bytes }
        // Closed from here: the error is only the noise it makes.
        if case .closed? = ending { return nil }
        if let error, !error.isHangUp { throw .unreachable(error.explanation) }
        return nil
    }

    private func write(_ bytes: Data) async throws(ProxmoxError) {
        if let ending { throw ending.error }
        let error = await withCheckedContinuation { continuation in
            connection.send(content: bytes, completion: .contentProcessed { continuation.resume(returning: $0) })
        }
        guard let error else { return }
        throw ending?.error ?? (error.isHangUp ? Ending.hungUp.error : .unreachable(error.explanation))
    }
}

/// The request holds a credential.
extension WebSocket: Concealed {
    var description: String { "WebSocket" }
}

extension NWError {
    /// A machine that hangs up while a key is on its way answers it with a reset. For whoever was typing, it is the same goodbye.
    fileprivate var isHangUp: Bool {
        switch self {
        case .posix(.ECONNRESET), .posix(.ENOTCONN), .posix(.EPIPE), .posix(.ENODATA): true
        default: false
        }
    }

    fileprivate var explanation: String {
        if case .posix(let code) = self { POSIXError(code).localizedDescription } else { localizedDescription }
    }
}
