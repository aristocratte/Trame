import Foundation
import Network

/// Host and port of a Proxmox VE API.
///
/// Only parsing creates one, so any value held by the app can be turned into a URL.
public struct ServerAddress: Hashable, Sendable {
    public static let defaultPort = 8006

    public let host: String
    public let port: Int
    /// `https://pve.lan:8006/api2/extjs`. With `json`, version 8 leaves its error messages in the HTTP reason phrase, which URLSession hides.
    let apiRoot: URL

    public enum ParsingError: Error, Equatable, Sendable {
        case empty
        case unusable
    }

    /// Accepts what people paste: `192.168.1.10`, `pve.lan:8006`, `https://pve.lan:8006/#v1`, `[fd00::1]`.
    public init(parsing input: String) throws(ParsingError) {
        var text = Substring(input.trimmingCharacters(in: .whitespacesAndNewlines))
        if let scheme = text.prefixMatch(of: /[A-Za-z][A-Za-z0-9+.\-]*:\/\//) {
            text = text[scheme.range.upperBound...]
        }
        text = text.prefix { !"/?#".contains($0) }
        guard !text.isEmpty else { throw .empty }

        // Brackets keep the colons of an IPv6 address apart from the one before a port.
        let authority = IPv6Address(String(text)) == nil ? String(text) : "[\(text)]"
        guard let match = authority.wholeMatch(of: /(\[[^\]]+\]|[^:\[\]]+)(?::([0-9]+))?/),
              let host = Self.canonicalHost(match.1)
        else { throw .unusable }

        let port = match.2.map { Int($0) ?? 0 } ?? Self.defaultPort
        guard (1...65_535).contains(port) else { throw .unusable }

        var components = URLComponents()
        components.scheme = "https"
        components.host = Self.bracketed(host)
        components.port = port
        components.path = "/api2/extjs"
        guard let apiRoot = components.url else { throw .unusable }

        self.host = host
        self.port = port
        self.apiRoot = apiRoot
    }

    /// `host`, or `host:port` when the port is not 8006.
    public var displayName: String {
        port == Self.defaultPort ? host : "\(Self.bracketed(host)):\(port)"
    }

    private static func bracketed(_ host: String) -> String {
        host.contains(":") ? "[\(host)]" : host
    }

    private static func canonicalHost(_ text: Substring) -> String? {
        if text.hasPrefix("[") {
            return IPv6Address(String(text.dropFirst().dropLast())).map { "\($0)" }
        }
        let name = text.lowercased()
        // The system completes `192.168.1` into 192.168.0.1, so whatever ends in a number has to be a whole IPv4 address.
        if name.wholeMatch(of: /(?:.*\.)?[0-9]+/) != nil {
            guard name.wholeMatch(of: /[0-9]{1,3}(?:\.[0-9]{1,3}){3}/) != nil else { return nil }
            return IPv4Address(name).map { "\($0)" }
        }
        return name.wholeMatch(of: /[a-z0-9_\-]+(?:\.[a-z0-9_\-]+)*/) == nil ? nil : name
    }
}
