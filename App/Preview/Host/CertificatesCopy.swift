import Foundation
import ProxmoxKit

/// The certificates of the copy, and an authority that believes any domain the whole Internet could know.
nonisolated struct CertificateVault: Sendable {
    fileprivate var own: HostCertificate?
    fileprivate var order = CertificateOrder()
    fileprivate var accounts: [CertificateAccount] = []
    fileprivate var proofs = [DomainProof.web]

    fileprivate static let made: [HostCertificate] = [
        HostCertificate(file: "pve-root-ca.pem", subject: "Proxmox Virtual Environment", issuer: "PVE Cluster Manager CA", names: [], ends: RecordedServer.date.addingTimeInterval(3_050 * 86_400)),
        HostCertificate(file: "pve-ssl.pem", subject: "aris.lan", issuer: "PVE Cluster Manager CA", names: ["127.0.0.1", "localhost", "192.168.1.125", "aris", "aris.lan"], ends: RecordedServer.date.addingTimeInterval(410 * 86_400)),
    ]
}

extension SystemCopy {
    func certificates(of node: Node.ID) -> [HostCertificate] { CertificateVault.made + [vault.own].compactMap(\.self) }

    func install(certificate chain: String, key: String?, on node: Node.ID) throws(ProxmoxError) {
        guard key != nil || vault.own != nil else { throw .invalid("key", "Attempted to upload custom certificate without (existing) key.") }
        vault.own = HostCertificate(file: "pveproxy-ssl.pem", subject: "pve.example.org", issuer: "Example CA", names: ["pve.example.org"], ends: Date.now.addingTimeInterval(365 * 86_400))
    }

    func removeCertificate(of node: Node.ID) { vault.own = nil }

    // An order

    func certificateOrder(of node: Node.ID) -> CertificateOrder { vault.order }
    func write(_ order: CertificateOrder, of node: Node.ID) { vault.order = order }
    func orderCertificate(for node: Node.ID) async throws(ProxmoxError) -> TaskID { try await fetch("acmenewcert") }

    func renewCertificate(of node: Node.ID) async throws(ProxmoxError) -> TaskID {
        guard vault.own != nil else { throw .rejected("No current (custom) certificate found, please order a new certificate!") }
        return try await fetch("acmerenew")
    }

    func revokeCertificate(of node: Node.ID) async throws(ProxmoxError) -> TaskID {
        try await link.book.start("acmerevoke", about: "", lasting: 2, writing: ["Loading ACME account details", "Revoking old certificate", "Deleting certificate files", "Restarting pveproxy to revert to self-signed certificates"]) { [weak self] () async throws(ProxmoxError) in await self?.keep(nil) }
    }

    private func fetch(_ kind: String) async throws(ProxmoxError) -> TaskID {
        let order = vault.order
        guard let first = order.domains.first else { throw .rejected("ACME domain list in node configuration is missing!") }
        let account = vault.accounts.contains { $0.name == order.account }
        // On the copy, the way to be turned down.
        let refused = order.domains.first { $0.name.hasPrefix("refus.") }
        let lines = ["Loading ACME account details", "Placing ACME order"] + order.domains.flatMap { domain in
            ["", "The validation for \(domain.name) is pending!", "Triggering validation", "Sleeping for 5 seconds"] + (domain == refused ? [] : ["Status is 'valid', domain '\(domain.name)' OK!"])
        } + (refused == nil ? ["", "All domains validated!", "", "Creating CSR", "Order is ready, finalizing order", "valid!", "", "Downloading certificate", "Setting pveproxy certificate and key", "Restarting pveproxy"] : [])
        return try await link.book.start(kind, about: "", lasting: 6, writing: lines) { [weak self] () async throws(ProxmoxError) in
            guard account else { throw .rejected("ACME account config file '\(order.account)' does not exist.") }
            if refused != nil { throw .rejected("validating challenge 'https://acme-v02.api.letsencrypt.org/acme/authz-v3/1' failed - status: invalid") }
            await self?.keep(HostCertificate(file: "pveproxy-ssl.pem", subject: first.name, issuer: "Let's Encrypt", names: order.domains.map(\.name), ends: Date.now.addingTimeInterval(90 * 86_400)))
        }
    }

    private func keep(_ certificate: HostCertificate?) { vault.own = certificate }

    // Those who give them

    func certificateAuthorities() -> [CertificateAuthority] {
        [.init(name: "Let's Encrypt V2", address: "https://acme-v02.api.letsencrypt.org/directory"), .init(name: "Let's Encrypt V2 Staging", address: "https://acme-staging-v02.api.letsencrypt.org/directory")]
    }

    func terms(of authority: CertificateAuthority.ID) throws(ProxmoxError) -> AuthorityTerms {
        guard let host = URL(string: authority)?.host(), host.contains(".") else { throw .rejected("GET to \(authority) failed") }
        return AuthorityTerms(address: "https://\(host.contains("letsencrypt") ? "letsencrypt.org/documents/LE-SA-v1.5.pdf" : "\(host)/terms")", wantsCustomer: !host.contains("letsencrypt"))
    }

    func certificateAccounts() -> [CertificateAccount.ID] { vault.accounts.map(\.name) }

    func certificateAccount(_ name: CertificateAccount.ID) throws(ProxmoxError) -> CertificateAccount {
        guard let account = vault.accounts.first(where: { $0.name == name }) else { throw .invalid("name", "ACME account config file '\(name)' does not exist.") }
        return account
    }

    func open(_ account: AccountRequest) async throws(ProxmoxError) -> TaskID {
        if vault.accounts.contains(where: { $0.name == account.name }) { throw .invalid("name", "ACME account config file '\(account.name)' already exists.") }
        return try await link.book.start("acmeregister", about: "", lasting: 2, writing: ["Generating ACME account key..", "Registering ACME account..", "Registration successful, account URL: 'https://acme-v02.api.letsencrypt.org/acme/acct/1'"]) { [weak self] () async throws(ProxmoxError) in
            await self?.replace(account.name, by: CertificateAccount(name: account.name, contacts: [account.contact], authority: account.authority))
        }
    }

    func change(contact: String, of account: CertificateAccount.ID) async throws(ProxmoxError) -> TaskID {
        let known = try certificateAccount(account)
        return try await link.book.start("acmeupdate", about: "", lasting: 1.5, writing: []) { [weak self] () async throws(ProxmoxError) in await self?.replace(account, by: CertificateAccount(name: account, contacts: [contact], authority: known.authority)) }
    }

    func close(_ account: CertificateAccount.ID) async throws(ProxmoxError) -> TaskID {
        try await link.book.start("acmedeactivate", about: "", lasting: 1.5, writing: []) { [weak self] () async throws(ProxmoxError) in await self?.replace(account, by: nil) }
    }

    private func replace(_ name: CertificateAccount.ID, by account: CertificateAccount?) { vault.accounts = vault.accounts.filter { $0.name != name } + [account].compactMap(\.self) }

    // How domains are proved

    func domainProofs() -> [DomainProof] { vault.proofs }
    func delete(_ proof: DomainProof.ID) { vault.proofs.removeAll { $0.id == proof } }

    func save(_ proof: DomainProof, isNew: Bool) throws(ProxmoxError) {
        if isNew, vault.proofs.contains(where: { $0.id == proof.id }) { throw .rejected("ACME plugin ID '\(proof.id)' already exists") }
        vault.proofs = vault.proofs.filter { $0.id != proof.id } + [proof]
    }

    func dnsProviders() -> [DNSProvider] {
        [
            DNSProvider(id: "acmedns", name: "acmedns"), DNSProvider(id: "azure", name: "Azure DNS"), DNSProvider(id: "cf", name: "Cloudflare Managed DNS", secrets: [.init(id: "CF_Account_ID", summary: "The Cloudflare Account ID"), .init(id: "CF_Token", summary: "The new Cloudflare API Token")]),
            DNSProvider(id: "duckdns", name: "DuckDNS", secrets: [.init(id: "DuckDNS_Token")]), DNSProvider(id: "gandi_livedns", name: "Gandi LiveDNS", secrets: [.init(id: "GANDI_LIVEDNS_TOKEN")]),
            DNSProvider(id: "ovh", name: "OVH", secrets: [.init(id: "OVH_END_POINT", summary: "ovh-eu"), .init(id: "OVH_AK", summary: "Application key"), .init(id: "OVH_AS", summary: "Application secret"), .init(id: "OVH_CK", summary: "Consumer key")]),
        ]
    }
}
