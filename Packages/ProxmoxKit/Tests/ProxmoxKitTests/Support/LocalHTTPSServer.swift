import Foundation
import Network
import Security
import Synchronization

/// A real HTTPS server on the loopback interface.
final class LocalHTTPSServer: Sendable {
    let port: UInt16
    /// The certificate it shows, in DER.
    let certificate: Data
    /// SHA-256 of the certificate, as openssl prints it.
    let fingerprint: String
    private let listener: NWListener
    private let log: Log

    private final class Log: Sendable {
        let requests = Mutex<[String]>([])
    }

    /// `answer` is a whole HTTP response, given to every request.
    init(answer: String, issuerURL: String? = nil) async throws {
        let own = try ThrowawayCertificate(commonName: "pve.test", issuerURL: issuerURL)
        certificate = own.der
        fingerprint = own.fingerprint

        let tls = NWProtocolTLS.Options()
        sec_protocol_options_set_local_identity(tls.securityProtocolOptions, own.identity)
        let parameters = NWParameters(tls: tls)
        // Loopback only, so that the firewall has nothing to ask.
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        listener = try NWListener(using: parameters)

        let queue = DispatchQueue(label: "LocalHTTPSServer")
        let log = Log()
        self.log = log
        listener.newConnectionHandler = { connection in
            connection.start(queue: queue)
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { data, _, _, _ in
                guard let data else { return connection.cancel() }
                log.requests.withLock { $0.append(String(decoding: data, as: UTF8.self)) }
                connection.send(content: Data(answer.utf8), completion: .contentProcessed { _ in connection.cancel() })
            }
        }
        port = try await Self.start(listener, on: queue)
    }

    deinit { listener.cancel() }

    /// The requests that got through the TLS handshake.
    var requests: [String] { log.requests.withLock { $0 } }

    static func json(_ body: String) -> String {
        "HTTP/1.1 200 OK\r\nContent-Type: application/json;charset=UTF-8\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n\(body)"
    }

    private static func start(_ listener: NWListener, on queue: DispatchQueue) async throws -> UInt16 {
        try await withCheckedThrowingContinuation { continuation in
            listener.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    listener.stateUpdateHandler = nil
                    continuation.resume(returning: listener.port?.rawValue ?? 0)
                case .failed(let error):
                    listener.stateUpdateHandler = nil
                    continuation.resume(throwing: error)
                default: break
                }
            }
            listener.start(queue: queue)
        }
    }
}
