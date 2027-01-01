/// What a host asks an authority for, in the protocol of Let’s Encrypt: ACME. It renews what it gets by itself.
public struct CertificateOrder: Hashable, Sendable {
    /// The name of a `CertificateAccount`.
    public var account: String
    public var domains: [Domain]
    let digest: String?

    public struct Domain: Hashable, Sendable {
        /// `pve.example.com`
        public var name: String
        /// How the authority checks that it is ours: the name of a `DomainProof`.
        public var proof: DomainProof.ID
        /// The record of the DNS to write in, when it is not that of the domain.
        public var alias: String

        public init(name: String = "", proof: DomainProof.ID = DomainProof.web.id, alias: String = "") { (self.name, self.proof, self.alias) = (name, proof, alias) }
    }

    public init(account: String = "default", domains: [Domain] = [], digest: String? = nil) { (self.account, self.domains, self.digest) = (account, domains, digest) }

    /// Proxmox has no room for more.
    public static let mostDomains = 6
}

/// How it can be proved that a domain is ours.
public struct DomainProof: Hashable, Sendable, Identifiable {
    /// `standalone`, `cloudflare`
    public var id: String
    /// Who holds the DNS, as `DNSProvider` knows it: `cf`. `nil` when the host answers by itself, on port 80.
    public var provider: DNSProvider.ID?
    /// What lets the host write there: `CF_Token` and its value.
    public var secrets: [String: String]
    /// For a DNS that is slow to spread.
    public var delay: Duration

    public init(id: String, provider: DNSProvider.ID?, secrets: [String: String] = [:], delay: Duration = .seconds(30)) {
        (self.id, self.provider, self.secrets, self.delay) = (id, provider, secrets, delay)
    }

    /// Always there. The authority comes and looks on port 80: it has to be open to the whole Internet.
    public static let web = DomainProof(id: "standalone", provider: nil)
}

/// A company that holds DNS records, and what it asks for to let them be written.
public struct DNSProvider: Hashable, Sendable, Identifiable {
    /// `cf`
    public let id: String
    /// `Cloudflare Managed DNS`
    public let name: String
    /// Empty when nobody has described them: they are then written by hand.
    public let secrets: [Secret]

    public struct Secret: Hashable, Sendable, Identifiable {
        /// `CF_Token`
        public let id: String
        /// `The new Cloudflare API Token`
        public let summary: String

        public init(id: String, summary: String = "") { (self.id, self.summary) = (id, summary) }
    }

    public init(id: String, name: String, secrets: [Secret] = []) { (self.id, self.name, self.secrets) = (id, name, secrets) }
}

extension ProxmoxClient {
    public func certificateOrder(of node: Node.ID) async throws(ProxmoxError) -> CertificateOrder {
        let answer = try await api.call(.get, ["nodes", node, "config"])
        let general = Fields(try answer["acme"].decodeIfPresent() ?? "")
        // These have no proof of their own: the host answers for them.
        var domains = (general["domains"] ?? "").split(separator: ";").map { CertificateOrder.Domain(name: String($0)) }
        for index in 0..<CertificateOrder.mostDomains {
            guard let text: String = try answer["acmedomain\(index)"].decodeIfPresent() else { continue }
            let fields = Fields(text)
            guard let name = fields["domain"] ?? fields.main else { continue }
            domains.append(.init(name: name, proof: fields["plugin"] ?? DomainProof.web.id, alias: fields["alias"] ?? ""))
        }
        return CertificateOrder(account: general["account"] ?? "default", domains: domains, digest: try answer["digest"].decodeIfPresent())
    }

    /// Only writes it down: nothing is asked of the authority yet.
    public func write(_ order: CertificateOrder, of node: Node.ID) async throws(ProxmoxError) {
        var parameters: Parameters = ["acme": "account=\(order.account)"]
        for (index, domain) in order.domains.prefix(CertificateOrder.mostDomains).enumerated() {
            parameters["acmedomain\(index)"] = "domain=\(domain.name),plugin=\(domain.proof)" + (domain.alias.isEmpty ? "" : ",alias=\(domain.alias)")
        }
        if order.domains.count < CertificateOrder.mostDomains { parameters["delete"] = (order.domains.count..<CertificateOrder.mostDomains).map { "acmedomain\($0)" }.joined(separator: ",") }
        parameters["digest"] = order.digest
        try await api.call(.put, ["nodes", node, "config"], parameters)
    }

    /// The first one, in the place of whatever visitors get now.
    public func orderCertificate(for node: Node.ID) async throws(ProxmoxError) -> TaskID { try await certificate(.post, of: node, ["force": "1"]) }

    /// Before its time, which Proxmox otherwise waits for: thirty days before the end.
    public func renewCertificate(of node: Node.ID) async throws(ProxmoxError) -> TaskID { try await certificate(.put, of: node, ["force": "1"]) }

    /// The authority no longer vouches for it, and visitors get the one Proxmox has made for itself.
    public func revokeCertificate(of node: Node.ID) async throws(ProxmoxError) -> TaskID { try await certificate(.delete, of: node) }

    private func certificate(_ method: ProxmoxAPI.Method, of node: Node.ID, _ parameters: Parameters = [:]) async throws(ProxmoxError) -> TaskID {
        try TaskID(parsing: await api.call(method, ["nodes", node, "certificates", "acme", "certificate"], parameters).decode())
    }
}
