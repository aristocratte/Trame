import ProxmoxKit

/// What says that a host is who it says it is, and who vouches for it.
nonisolated protocol CertificateLink: Sendable {
    func certificates(of node: Node.ID) async throws(ProxmoxError) -> [HostCertificate]
    func install(certificate chain: String, key: String?, on node: Node.ID) async throws(ProxmoxError)
    func removeCertificate(of node: Node.ID) async throws(ProxmoxError)

    func certificateOrder(of node: Node.ID) async throws(ProxmoxError) -> CertificateOrder
    func write(_ order: CertificateOrder, of node: Node.ID) async throws(ProxmoxError)
    func orderCertificate(for node: Node.ID) async throws(ProxmoxError) -> TaskID
    func renewCertificate(of node: Node.ID) async throws(ProxmoxError) -> TaskID
    func revokeCertificate(of node: Node.ID) async throws(ProxmoxError) -> TaskID

    func certificateAuthorities() async throws(ProxmoxError) -> [CertificateAuthority]
    func terms(of authority: CertificateAuthority.ID) async throws(ProxmoxError) -> AuthorityTerms
    func certificateAccounts() async throws(ProxmoxError) -> [CertificateAccount.ID]
    func certificateAccount(_ name: CertificateAccount.ID) async throws(ProxmoxError) -> CertificateAccount
    func open(_ account: AccountRequest) async throws(ProxmoxError) -> TaskID
    func change(contact: String, of account: CertificateAccount.ID) async throws(ProxmoxError) -> TaskID
    func close(_ account: CertificateAccount.ID) async throws(ProxmoxError) -> TaskID

    func domainProofs() async throws(ProxmoxError) -> [DomainProof]
    func dnsProviders() async throws(ProxmoxError) -> [DNSProvider]
    func save(_ proof: DomainProof, isNew: Bool) async throws(ProxmoxError)
    func delete(_ proof: DomainProof.ID) async throws(ProxmoxError)
}
