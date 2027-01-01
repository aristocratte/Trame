import Foundation

/// Calls the API of one server as one account.
///
/// Only a `ServerTrust` makes one, so a credential never goes to a server nobody has vouched for.
struct ProxmoxAPI: Sendable {
    enum Method: String {
        case get = "GET"
        case post = "POST"
        case put = "PUT"
        case delete = "DELETE"
    }

    let address: ServerAddress
    private let connection: ServerConnection
    private var credential: Credential?
    private let rootPass: RootPass?

    init(address: ServerAddress, trust: ServerTrust, credential: Credential? = nil, rootPass: RootPass? = nil, configuration: URLSessionConfiguration = .proxmox) {
        self.address = address
        self.credential = credential
        self.rootPass = rootPass
        connection = ServerConnection(.require(trust), configuration: configuration)
    }

    /// The same connection, with another credential.
    func acting(as credential: Credential) -> ProxmoxAPI {
        var copy = self
        copy.credential = credential
        return copy
    }

    /// As root himself, for what Proxmox does otherwise, or not at all, when it is asked by a token. Throws `rootOnly` when nobody lets him in.
    func actingAsRoot(for reason: String) async throws(ProxmoxError) -> ProxmoxAPI {
        guard let session = await rootPass?(reason) else { throw .rootOnly(reason) }
        return acting(as: .session(session))
    }

    /// Returns what Proxmox put under `data`.
    @discardableResult
    func call(
        _ method: Method,
        _ path: [String],
        _ parameters: Parameters = [:]
    ) async throws(ProxmoxError) -> Payload {
        let envelope = try await envelope(method, path, parameters)
        return Payload(path: envelope.path, value: envelope["data"].value)
    }

    /// The whole answer, for what Proxmox puts beside `data`: the changes of a network that wait to be applied.
    func envelope(_ method: Method, _ path: [String], _ parameters: Parameters = [:]) async throws(ProxmoxError) -> Payload {
        do {
            return try await exchange(method, path, parameters)
        } catch .rootOnly(let refusal) {
            // Nothing has been done yet: the same can be asked again, by root this time.
            return try await actingAsRoot(for: refusal).exchange(method, path, parameters)
        }
    }

    private func exchange(_ method: Method, _ path: [String], _ parameters: Parameters) async throws(ProxmoxError) -> Payload {
        try Self.read(try await connection.exchange(try request(method, path, parameters)), of: path)
    }

    /// What a program of the server prints, passed on as it comes: a journal. It says what it found, and maybe not that all went well.
    func printout(_ path: [String], _ parameters: Parameters = [:]) async throws(ProxmoxError) -> Payload {
        let answer = try await connection.exchange(try request(.get, path, parameters))
        if let data = try Payload(answer: answer.body, to: Self.readable(path)) { return data }
        guard answer.httpStatus == 200, let data = Payload(bare: answer.body, to: Self.readable(path)) else { throw ProxmoxError(withoutEnvelope: answer.httpStatus) }
        return data
    }

    /// Sends a file along with the parameters. Its size does not matter: it is read as it goes.
    func send(_ dispatch: FileDispatch, to path: [String]) async throws(ProxmoxError) -> Payload {
        var request = try request(.post, path, [:])
        dispatch.fill(&request)
        let envelope = try Self.read(try await connection.exchange(request, following: dispatch), of: path)
        return Payload(path: envelope.path, value: envelope["data"].value)
    }

    private static func read(_ answer: (body: Data, httpStatus: Int), of path: [String]) throws(ProxmoxError) -> Payload {
        guard let envelope = try Payload(envelope: answer.body, to: readable(path)) else { throw ProxmoxError(withoutEnvelope: answer.httpStatus) }
        return envelope
    }

    /// A conversation with the same server, behind the same certificate and as the same account. Nothing is sent before it is opened.
    func webSocket(_ path: [String], _ parameters: Parameters) throws(ProxmoxError) -> WebSocket {
        WebSocket(to: address, behind: connection.gate, asking: try request(.get, path, parameters))
    }

    private func request(_ method: Method, _ path: [String], _ parameters: Parameters) throws(ProxmoxError) -> URLRequest {
        var target = address.apiRoot.absoluteString + path.map { "/" + $0.percentEncoded }.joined()
        var body: Data?
        switch method {
        case .post, .put: body = Data(parameters.formEncoded.utf8)
        case .get, .delete: if !parameters.isEmpty { target += "?" + parameters.formEncoded }
        }
        guard let url = URL(string: target) else { throw .unexpectedResponse("\(Self.readable(path)): not a usable path") }

        var request = URLRequest(url: url)
        request.httpMethod = method.rawValue
        if let body {
            request.httpBody = body
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        }
        credential?.sign(&request)
        return request
    }

    private static func readable(_ path: [String]) -> String { "/" + path.joined(separator: "/") }
}
