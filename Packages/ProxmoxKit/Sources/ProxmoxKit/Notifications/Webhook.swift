import Foundation

/// A request to a web address. Its address, the values of its headers and its body are templates: see `MessageTemplate`.
public struct Webhook: Hashable, Sendable {
    public var method = Method.post
    /// `https://ntfy.example.com/{{ secrets.topic }}`
    public var address = ""
    public var headers: [Header] = []
    public var body = ""
    /// The names of what it keeps secret. What is behind them is never told.
    public var secrets: [String] = []

    public enum Method: String, CaseIterable, Hashable, Sendable { case post, put, get }

    public struct Header: Hashable, Sendable {
        public var name: String
        public var value: String

        public init(_ name: String, _ value: String) { (self.name, self.value) = (name, value) }
    }

    public init(method: Method = .post, address: String = "", headers: [Header] = [], body: String = "", secrets: [String] = []) {
        (self.method, self.address, self.headers, self.body, self.secrets) = (method, address, headers, body, secrets)
    }
}

extension Webhook {
    init(_ entry: Payload) throws(ProxmoxError) {
        address = try entry["url"].decode()
        method = Method(rawValue: try entry["method"].decodeIfPresent() ?? "") ?? .post
        body = try Self.read(try entry["body"].decodeIfPresent() ?? "", at: entry.path + ".body")
        headers = try entry["header"].texts().map { text throws(ProxmoxError) in
            let fields = Fields(text)
            return Header(fields["name"] ?? "", try Self.read(fields["value"] ?? "", at: entry.path + ".header"))
        }
        secrets = try entry["secret"].texts().compactMap { Fields($0)["name"] }
    }

    func fill(_ options: inout NotificationOptions, with secrets: NotificationSecrets) {
        options.set("url", address)
        options.set("method", method.rawValue)
        options.set("body", Self.written(body))
        options.set("header", headers.map { "name=\($0.name),value=\(Self.written($0.value))" })
        // A name alone keeps what the server has. One that is left out is forgotten.
        options.set("secret", self.secrets.map { secrets[$0].isEmpty ? "name=\($0)" : "name=\($0),value=\(Self.written(secrets[$0]))" })
    }

    private static func written(_ text: String) -> String { Data(text.utf8).base64EncodedString() }

    private static func read(_ text: String, at path: String) throws(ProxmoxError) -> String {
        guard let data = Data(base64Encoded: text), let read = String(data: data, encoding: .utf8) else { throw .unexpectedResponse("\(path): expected a text in base 64") }
        return read
    }
}
