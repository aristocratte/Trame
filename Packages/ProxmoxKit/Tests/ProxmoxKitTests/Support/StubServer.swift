import Foundation
import Synchronization
@testable import ProxmoxKit

/// Answers in place of a Proxmox server, behind the real `URLSession`: what it receives is what production sends.
final class StubServer: Sendable {
    enum Reply: Sendable {
        /// A success of the `extjs` formatter, with this JSON under `data`.
        case data(String)
        /// Any body, with an HTTP status.
        case http(Int, String)
        case failure(URLError.Code)
        /// Never answers.
        case silence

        static func refusal(status: Int, message: String, errors: String = "{}") -> Reply {
            .http(200, #"{"success":0,"data":null,"status":\#(status),"message":"\#(message)","errors":\#(errors)}"#)
        }
    }

    struct Request: Sendable {
        /// `GET /cluster/resources`, as sent, so still percent-encoded.
        let line: String
        let query: String?
        let headers: [String: String]
        let body: String
    }

    let address: ServerAddress
    private let replies: Mutex<[String: [Reply]]>
    private let received = Mutex<[Request]>([])

    /// Replies are found by method and decoded path. When several are given they are used in turn, and the last one stays.
    init(_ replies: [String: [Reply]]) throws {
        self.replies = Mutex(replies)
        address = try ServerAddress(parsing: "\(UUID().uuidString.lowercased()).test")
        StubProtocol.servers.withLock { $0[address.host] = self }
    }

    convenience init(_ line: String, _ reply: Reply) throws {
        try self.init([line: [reply]])
    }

    var requests: [Request] { received.withLock { $0 } }

    var client: ProxmoxClient { client() }
    func client(rootPass: RootPass? = nil) -> ProxmoxClient { ProxmoxClient(api: api(credential: .token(.sample), rootPass: rootPass)) }
    var signIn: SignIn { SignIn(api: api(credential: nil)) }

    private func api(credential: Credential?, rootPass: RootPass? = nil) -> ProxmoxAPI {
        let configuration = URLSessionConfiguration.proxmox
        configuration.protocolClasses = [StubProtocol.self]
        return ProxmoxAPI(address: address, trust: .system, credential: credential, rootPass: rootPass, configuration: configuration)
    }

    fileprivate func reply(to request: URLRequest) -> Reply {
        let root = "/api2/extjs"
        let sentPath = request.url?.path(percentEncoded: true).dropFirst(root.count) ?? ""
        let method = request.httpMethod ?? ""
        received.withLock {
            $0.append(Request(
                line: "\(method) \(sentPath)",
                query: request.url?.query(percentEncoded: true),
                headers: request.allHTTPHeaderFields ?? [:],
                body: request.bodyText
            ))
        }
        let key = "\(method) \(sentPath.removingPercentEncoding ?? "")"
        return replies.withLock {
            guard let next = $0[key]?.first else { return .refusal(status: 501, message: "nothing prepared for \(key)") }
            if $0[key, default: []].count > 1 { $0[key]?.removeFirst() }
            return next
        }
    }
}

final class StubProtocol: URLProtocol {
    static let servers = Mutex<[String: StubServer]>([:])

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, let server = Self.servers.withLock({ $0[url.host() ?? ""] }) else { return }
        let (status, body): (Int, String)
        switch server.reply(to: request) {
        case .data(let json): (status, body) = (200, #"{"success":1,"data":\#(json)}"#)
        case .http(let code, let text): (status, body) = (code, text)
        case .failure(let code):
            client?.urlProtocol(self, didFailWithError: URLError(code))
            return
        case .silence: return
        }
        guard let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

extension URLRequest {
    /// `URLSession` hands bodies to protocols as streams.
    fileprivate var bodyText: String {
        guard let stream = httpBodyStream else { return String(decoding: httpBody ?? Data(), as: UTF8.self) }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 {
            data.append(contentsOf: buffer[..<count])
        }
        return String(decoding: data, as: UTF8.self)
    }
}
