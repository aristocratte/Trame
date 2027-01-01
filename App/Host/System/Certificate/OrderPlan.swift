import ProxmoxKit

/// A certificate about to be ordered: for which domains, by whom, and what has to be made first.
nonisolated struct OrderPlan: Hashable, Sendable {
    var order: CertificateOrder
    /// The account to open, `nil` when one that exists will do.
    var request: AccountRequest?
    /// New ways into a DNS.
    var drafts: [DomainProof] = []

    static let usualAuthority = "https://acme-v02.api.letsencrypt.org/directory"

    init(order: CertificateOrder, request: AccountRequest? = nil, drafts: [DomainProof] = []) { (self.order, self.request, self.drafts) = (order, request, drafts) }

    /// As far as it is known, with an empty line to start from.
    init(_ standing: CertificateBlock.Standing) {
        order = standing.order
        if order.domains.isEmpty { order.domains = [.init()] }
        if let first = standing.accounts.first, !standing.accounts.contains(order.account) { order.account = first }
        if standing.accounts.isEmpty { request = AccountRequest(authority: Self.usualAuthority) }
    }

    var usedDrafts: [DomainProof] { drafts.filter { draft in order.domains.contains { $0.proof == draft.id } } }

    /// `*.example.org` is all of them at once, which only the DNS can prove.
    func check(_ domain: CertificateOrder.Domain) -> TypingCheck {
        if domain.name.isEmpty { return .empty }
        let name = domain.name.hasPrefix("*.") ? String(domain.name.dropFirst(2)) : domain.name
        guard TypedText.hostName(name) != nil else { return .unfinished("Un nom complet, comme pve.example.org") }
        if !name.contains(".") { return .unfinished("Un nom complet, comme pve.example.org") }
        if ["lan", "local", "home", "internal", "arpa"].contains(name.split(separator: ".").last.map(String.init)) { return .wrong("Un nom que tout Internet connaît\u{00A0}: celui-ci ne vaut que chez vous") }
        if name != domain.name, domain.proof == DomainProof.web.id { return .wrong("Seul le DNS peut prouver une étoile") }
        return order.domains.count { $0.name == domain.name } > 1 ? .wrong("Il y est déjà") : .valid
    }

    /// Whatever is missing keeps it from being sent.
    func isReady(terms: AuthorityTerms?, hasAgreed: Bool) -> Bool {
        guard !order.domains.isEmpty, order.domains.allSatisfy({ check($0) == .valid }), usedDrafts.allSatisfy({ $0.provider != nil && $0.secrets.values.contains { !$0.isEmpty } }) else { return false }
        guard let request else { return true }
        return SystemChecks.mail(request.contact) == .valid && terms != nil && (terms?.address == nil || hasAgreed) && (terms?.wantsCustomer != true || !request.customer.isEmpty && !request.customerKey.isEmpty)
    }

    /// Goes through a DNS that is not known yet for one domain.
    mutating func proveByNewDNS(_ index: Int, besides known: [DomainProof]) {
        let taken = Set(known.map(\.id) + drafts.map(\.id))
        let id = (1...).lazy.map { $0 == 1 ? "dns" : "dns\($0)" }.first { !taken.contains($0) } ?? "dns"
        drafts.append(DomainProof(id: id, provider: nil))
        order.domains[index].proof = id
    }

    /// With each new way into a DNS called after who holds it: `ovh`.
    func named(besides known: Set<DomainProof.ID>) -> OrderPlan {
        var (plan, taken) = (self, known)
        plan.drafts = usedDrafts.map { draft in
            // A name starts with a letter there.
            let name = (draft.provider ?? draft.id).replacing(/^[0-9]/) { "dns-\($0.0)" }
            let id = ([name] + (2...99).map { "\(name)-\($0)" }).first { !taken.contains($0) } ?? draft.id
            taken.insert(id)
            for index in plan.order.domains.indices where order.domains[index].proof == draft.id { plan.order.domains[index].proof = id }
            var named = draft
            named.id = id
            return named
        }
        return plan
    }
}
