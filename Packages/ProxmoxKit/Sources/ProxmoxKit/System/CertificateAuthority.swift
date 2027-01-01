import Foundation

/// Somebody who gives certificates to whoever proves that a domain is theirs.
public struct CertificateAuthority: Hashable, Sendable, Identifiable {
    /// `Let's Encrypt V2`
    public let name: String
    public let address: String
    public var id: String { address }

    public init(name: String, address: String) { (self.name, self.address) = (name, address) }
}

/// What an authority wants before it opens an account.
public struct AuthorityTerms: Hashable, Sendable {
    /// Where they can be read. To send it back is to agree.
    public let address: String?
    /// Whether it only knows people who already are its customers.
    public let wantsCustomer: Bool

    public init(address: String?, wantsCustomer: Bool = false) { (self.address, self.wantsCustomer) = (address, wantsCustomer) }
}

/// Who a host is for an authority.
public struct CertificateAccount: Hashable, Sendable, Identifiable {
    /// `default`
    public let name: String
    /// Where the authority writes when a certificate is about to end.
    public let contacts: [String]
    public let authority: String
    public var id: String { name }

    public init(name: String, contacts: [String], authority: String) { (self.name, self.contacts, self.authority) = (name, contacts, authority) }
}

/// An account to open.
public struct AccountRequest: Hashable, Sendable {
    public var name: String
    public var contact: String
    public var authority: CertificateAuthority.ID
    /// The address of the terms that were agreed to.
    public var terms: String?
    /// What says who a customer is, for the authorities that want one.
    public var customer = ""
    public var customerKey = ""

    public init(name: String = "default", contact: String = "", authority: CertificateAuthority.ID, terms: String? = nil) {
        (self.name, self.contact, self.authority, self.terms) = (name, contact, authority, terms)
    }
}

extension ProxmoxClient {
    /// Those Proxmox knows by name. Any other can be given by its address.
    public func certificateAuthorities() async throws(ProxmoxError) -> [CertificateAuthority] {
        try await api.call(.get, ["cluster", "acme", "directories"]).elements().map { entry throws(ProxmoxError) in
            CertificateAuthority(name: try entry["name"].decode(), address: try entry["url"].decode())
        }
    }

    /// The host asks the authority itself.
    public func terms(of authority: CertificateAuthority.ID) async throws(ProxmoxError) -> AuthorityTerms {
        let answer = try await api.call(.get, ["cluster", "acme", "meta"], ["directory": authority])
        return AuthorityTerms(address: try answer["termsOfService"].decodeIfPresent(), wantsCustomer: try answer["externalAccountRequired"].decodeIfPresent() ?? false)
    }

    public func certificateAccounts() async throws(ProxmoxError) -> [CertificateAccount.ID] {
        try await api.call(.get, ["cluster", "acme", "account"]).elements().map { entry throws(ProxmoxError) in try entry["name"].decode() }
    }

    /// Only root may read it, as all that follows.
    public func certificateAccount(_ name: CertificateAccount.ID) async throws(ProxmoxError) -> CertificateAccount {
        let answer = try await api.call(.get, ["cluster", "acme", "account", name])
        let contacts = answer["account"]["contact"]
        return CertificateAccount(
            name: name, contacts: contacts.isAbsent ? [] : try contacts.elements().map { contact throws(ProxmoxError) in (try contact.decode() as String).replacing(/^mailto:/, with: "") },
            authority: try answer["directory"].decodeIfPresent() ?? ""
        )
    }

    public func open(_ account: AccountRequest) async throws(ProxmoxError) -> TaskID {
        var parameters: Parameters = ["name": account.name, "contact": account.contact, "directory": account.authority]
        parameters["tos_url"] = account.terms
        if !account.customer.isEmpty { (parameters["eab-kid"], parameters["eab-hmac-key"]) = (account.customer, account.customerKey) }
        return try TaskID(parsing: await api.call(.post, ["cluster", "acme", "account"], parameters).decode())
    }

    public func change(contact: String, of account: CertificateAccount.ID) async throws(ProxmoxError) -> TaskID {
        try TaskID(parsing: await api.call(.put, ["cluster", "acme", "account", account], ["contact": contact]).decode())
    }

    /// For good: the authority forgets it.
    public func close(_ account: CertificateAccount.ID) async throws(ProxmoxError) -> TaskID {
        try TaskID(parsing: await api.call(.delete, ["cluster", "acme", "account", account]).decode())
    }

    // How domains are proved

    public func domainProofs() async throws(ProxmoxError) -> [DomainProof] {
        try await api.call(.get, ["cluster", "acme", "plugins"]).elements().map { entry throws(ProxmoxError) in
            DomainProof(
                id: try entry["plugin"].decode(), provider: try entry["type"].decode() == "standalone" ? nil : try entry["api"].decodeIfPresent(),
                secrets: DomainProof.secrets(in: try entry["data"].decodeIfPresent() ?? ""), delay: try entry["validation-delay"].decodeIfPresent() ?? .seconds(30)
            )
        }
    }

    public func dnsProviders() async throws(ProxmoxError) -> [DNSProvider] {
        try await api.call(.get, ["cluster", "acme", "challenge-schema"]).elements().map { entry throws(ProxmoxError) -> DNSProvider? in
            guard try entry["type"].decode() == "dns" else { return nil }
            let id: String = try entry["id"].decode()
            let secrets = try entry["schema"]["fields"].fields.map { id, field throws(ProxmoxError) in DNSProvider.Secret(id: id, summary: try field["description"].decodeIfPresent() ?? "") }
            return DNSProvider(id: id, name: try entry["name"].decodeIfPresent() ?? id, secrets: secrets)
        }.compactMap(\.self)
    }

    /// - Parameter isNew: Proxmox does not write over one that is there unless it is told that it is.
    public func save(_ proof: DomainProof, isNew: Bool) async throws(ProxmoxError) {
        var parameters: Parameters = ["data": Data(proof.written.utf8).base64EncodedString(), "validation-delay": String(proof.delay.components.seconds)]
        parameters["api"] = proof.provider
        if isNew { (parameters["id"], parameters["type"]) = (proof.id, "dns") }
        try await api.call(isNew ? .post : .put, ["cluster", "acme", "plugins"] + (isNew ? [] : [proof.id]), parameters)
    }

    public func delete(_ proof: DomainProof.ID) async throws(ProxmoxError) {
        try await api.call(.delete, ["cluster", "acme", "plugins", proof])
    }
}

extension DomainProof {
    /// `CF_Account_ID=…`, a line each.
    fileprivate var written: String { secrets.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: "\n") }

    /// Written in base 64, and given back in one form or the other.
    fileprivate static func secrets(in text: String) -> [String: String] {
        let plain = Data(base64Encoded: text).flatMap { String(data: $0, encoding: .utf8) }.flatMap { $0.contains("=") ? $0 : nil } ?? text
        return Dictionary(plain.split(separator: "\n").compactMap { line in line.firstIndex(of: "=").map { (String(line[..<$0]), String(line[line.index(after: $0)...])) } }) { $1 }
    }
}
