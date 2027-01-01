import CFNetwork
import CryptoKit
import Foundation

/// How a WebSocket begins (RFC 6455, section 4): a request like any other, to which the server answers that the same connection now carries something else.
struct WebSocketHandshake {
    private let request: URLRequest
    private let key = Data((0..<16).map { _ in UInt8.random(in: .min ... .max) }).base64EncodedString()
    private let answer = CFHTTPMessageCreateEmpty(nil, false).takeRetainedValue()
    private var size = 0

    /// Far more than Proxmox ever says here.
    private static let limit = 65_536

    init(_ request: URLRequest) {
        self.request = request
    }

    /// The request, with whatever its credential added to it.
    var question: Data {
        let target = request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) } ?? URLComponents()
        let fields = [
            "Host": "\(target.encodedHost ?? ""):\(target.port ?? ServerAddress.defaultPort)",
            // Services that shield a site turn away whoever does not say what it is.
            "User-Agent": "ProxmoxKit",
            "Connection": "Upgrade",
            "Upgrade": "websocket",
            "Sec-WebSocket-Version": "13",
            "Sec-WebSocket-Key": key,
        ].merging(request.allHTTPHeaderFields ?? [:]) { own, _ in own }
        let lines = ["GET \(target.percentEncodedPath)?\(target.percentEncodedQuery ?? "") HTTP/1.1"]
            + fields.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }
        return Data((lines.joined(separator: "\r\n") + "\r\n\r\n").utf8)
    }

    /// Takes the answer as it comes, `nil` when the server hangs up.
    /// - Returns: `nil` as long as something is missing, then the bytes that followed the answer: they are already the WebSocket's.
    mutating func read(_ bytes: Data?) throws(ProxmoxError) -> Data? {
        if let bytes {
            size += bytes.count
            let isReadable = bytes.withUnsafeBytes { CFHTTPMessageAppendBytes(answer, $0.bindMemory(to: UInt8.self).baseAddress!, $0.count) }
            guard isReadable else { throw .notProxmox }
        }
        let isEndless = size > Self.limit
        guard CFHTTPMessageIsHeaderComplete(answer) else {
            if bytes == nil || isEndless { throw .notProxmox }
            return nil
        }
        // Whatever is not HTTP passes for a success, with an empty status line.
        guard let line = CFHTTPMessageCopyResponseStatusLine(answer)?.takeRetainedValue() as String?, !line.isEmpty else { throw .notProxmox }
        let status = CFHTTPMessageGetResponseStatusCode(answer)
        let rest = CFHTTPMessageCopyBody(answer)?.takeRetainedValue() as Data? ?? Data()
        if status == 101 {
            let proof = Data(Insecure.SHA1.hash(data: Data("\(key)258EAFA5-E914-47DA-95CA-C5AB0DC85B11".utf8))).base64EncodedString()
            guard field("Sec-WebSocket-Accept") == proof else { throw .notProxmox }
            return rest
        }
        if bytes != nil, !isEndless, rest.count < field("Content-Length").flatMap(Int.init) ?? 0 { return nil }
        throw refusal(status, rest)
    }

    private func field(_ name: String) -> String? {
        CFHTTPMessageCopyHeaderFieldValue(answer, name as CFString)?.takeRetainedValue() as String?
    }

    private func refusal(_ status: Int, _ body: Data) -> ProxmoxError {
        let nothingGetsThrough = ProxmoxError.rejected("Something in front of Proxmox does not let WebSockets through.")
        do throws(ProxmoxError) {
            // Proxmox has answered the question without seeing that it was about a WebSocket.
            if try Payload(answer: body, to: request.url?.path() ?? "") != nil { return nothingGetsThrough }
        } catch {
            return error
        }
        let reason = ProxmoxError(withoutEnvelope: status)
        return reason == .notProxmox ? nothingGetsThrough : reason
    }
}
