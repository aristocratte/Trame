import Foundation

/// A certificate of a host: what tells a browser, or this app, that it is talking to the right one.
public struct HostCertificate: Hashable, Sendable, Identifiable {
    /// `pveproxy-ssl.pem`
    public let file: String
    /// Who it is for: `aris.lan`
    public let subject: String
    /// Who vouches for it: `Let's Encrypt`, `Proxmox Virtual Environment`.
    public let issuer: String
    /// All the names and addresses it holds for.
    public let names: [String]
    public let ends: Date

    public var id: String { file }

    public init(file: String, subject: String, issuer: String, names: [String], ends: Date) {
        (self.file, self.subject, self.issuer, self.names, self.ends) = (file, subject, issuer, names, ends)
    }

    /// Put there by somebody, or ordered. Proxmox makes the others for itself.
    public var isOwn: Bool { file == "pveproxy-ssl.pem" }
    /// It signs the others, and is never shown to a visitor.
    public var isAuthority: Bool { file == "pve-root-ca.pem" }
}

extension [HostCertificate] {
    /// The one visitors get.
    public var shown: HostCertificate? { first(where: \.isOwn) ?? first { !$0.isAuthority } }
}

extension ProxmoxClient {
    public func certificates(of node: Node.ID) async throws(ProxmoxError) -> [HostCertificate] {
        try await api.call(.get, ["nodes", node, "certificates", "info"]).elements().map { entry throws(ProxmoxError) in
            HostCertificate(
                file: try entry["filename"].decode(), subject: Self.name(in: try entry["subject"].decodeIfPresent() ?? "", preferring: "CN"),
                issuer: Self.name(in: try entry["issuer"].decodeIfPresent() ?? "", preferring: "O"),
                names: entry["san"].isAbsent ? [] : try entry["san"].elements().map { name throws(ProxmoxError) in try name.decode() }, ends: try entry["notafter"].decode()
            )
        }
    }

    /// Takes the place of the one visitors get. The web interface, and this app with it, lets go for a second.
    /// - Parameters:
    ///   - chain: in PEM, the one of the host first.
    ///   - key: `nil` to keep the one that is there.
    public func install(certificate chain: String, key: String?, on node: Node.ID) async throws(ProxmoxError) {
        var parameters: Parameters = ["certificates": chain, "force": "1", "restart": "1"]
        parameters["key"] = key
        try await api.call(.post, ["nodes", node, "certificates", "custom"], parameters)
    }

    /// Visitors get the one Proxmox has made for itself again.
    public func removeCertificate(of node: Node.ID) async throws(ProxmoxError) {
        try await api.call(.delete, ["nodes", node, "certificates", "custom"], ["restart": "1"])
    }

    /// `/OU=PVE Cluster Node/O=Proxmox Virtual Environment/CN=aris.lan` → `aris.lan`
    private static func name(in subject: String, preferring key: String) -> String {
        var parts: [Substring: Substring] = [:]
        for part in subject.split(separator: "/") { if let equals = part.firstIndex(of: "=") { parts[part[..<equals]] = part[part.index(after: equals)...] } }
        return String(parts[Substring(key)] ?? parts["CN"] ?? Substring(subject))
    }
}
