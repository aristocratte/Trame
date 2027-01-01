import ProxmoxKit
import SwiftUI

/// Everything it takes to get a certificate that browsers know, in one window: the domains, how each is proved, and the account it is asked with.
struct OrderSheet: View {
    @State var plan: OrderPlan
    let accounts: [CertificateAccount.ID]
    let proofs: [DomainProof]
    let link: any CertificateLink
    let send: (OrderPlan) -> Void

    @State private var providers: [DNSProvider] = []
    @State private var authorities: [CertificateAuthority] = []
    @State private var terms: Reading<AuthorityTerms> = .pending
    @State private var hasAgreed = false

    /// In the list of the ways to prove a domain, the one that makes a new one.
    private static let newDNS = ""

    var body: some View {
        SheetFrame(title: "Let’s Encrypt", symbol: "checkmark.seal", confirmation: "Commander", isReady: plan.isReady(terms: terms.value, hasAgreed: hasAgreed), width: 620) {
            plan.request?.terms = terms.value?.address
            send(plan)
        } content: {
            Field(title: "Domaines, et comment prouver qu’ils sont à vous") {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(plan.order.domains.indices, id: \.self) { domainRow($0) }
                    if plan.order.domains.count < CertificateOrder.mostDomains {
                        Button { withAnimation(Motion.layout) { plan.order.domains.append(.init(proof: plan.order.domains.last?.proof ?? DomainProof.web.id)) } } label: { Label("Ajouter un domaine", systemImage: "plus") }.buttonStyle(.secondary)
                    }
                }
            }
            ForEach($plan.drafts) { $draft in if plan.usedDrafts.contains(where: { $0.id == draft.id }) { DNSAccessFields(proof: $draft, providers: providers) } }
            account
            if plan.order.domains.contains(where: { $0.proof != DomainProof.web.id }) || plan.request != nil { AdvancedFold { details } }
            Consequence(text: "Proxmox le renouvellera de lui-même. Trame demandera de reconnaître chaque nouveau certificat, sauf si elle joint le serveur par l’un de ces noms.")
        }
        .task { providers = (try? await link.dnsProviders()) ?? [] }
        .task { authorities = (try? await link.certificateAuthorities()) ?? [] }
        .task(id: plan.request?.authority) {
            guard let authority = plan.request?.authority else { return }
            (terms, hasAgreed) = (.pending, false)
            // Another one may be on its way, letter by letter.
            guard (try? await Task.sleep(for: .seconds(authority == OrderPlan.usualAuthority ? 0 : 0.6))) != nil else { return }
            let read = await Reading { [link] () async throws(ProxmoxError) in try await link.terms(of: authority) }
            if !Task.isCancelled { terms = read }
        }
    }

    private func domainRow(_ index: Int) -> some View {
        HStack(alignment: .top, spacing: 8) {
            CheckedEntry(title: "Domaine", text: Binding { plan.order.domains[index].name } set: { plan.order.domains[index].name = $0.lowercased() }, prompt: "pve.example.org", check: plan.check(plan.order.domains[index]))
            PickerField(title: "Preuve", selection: Binding { plan.order.domains[index].proof } set: { chosen in
                withAnimation(Motion.layout) { if chosen == Self.newDNS { plan.proveByNewDNS(index, besides: proofs) } else { plan.order.domains[index].proof = chosen } }
            }, choices: ways).frame(width: 220)
            IconButton(symbol: "trash", title: "Retirer ce domaine", isFilled: false) { withAnimation(Motion.layout) { _ = plan.order.domains.remove(at: index) } }.disabled(plan.order.domains.count == 1)
        }
    }

    private var ways: [Choice<DomainProof.ID>] {
        [Choice(DomainProof.web.id, "Port 80 ouvert à Internet")] + others.map { Choice($0.id, name(of: $0)) } + [Choice(Self.newDNS, "Par un autre DNS…")]
    }

    private var others: [DomainProof] { proofs.filter { $0.provider != nil } + plan.usedDrafts }

    /// By who holds the DNS, and by its own name when that one holds several.
    private func name(of proof: DomainProof) -> String {
        guard let provider = proof.provider else { return "Par le DNS" }
        let holder = providers.first { $0.id == provider }?.name ?? provider
        return "Par le DNS, \(holder)" + (others.count { $0.provider == provider } > 1 ? " (\(proof.id))" : "")
    }

    @ViewBuilder private var account: some View {
        if plan.request != nil {
            Field(title: "Votre adresse électronique, pour être prévenu") {
                CheckedEntry(title: "Adresse électronique", text: Binding { plan.request?.contact ?? "" } set: { plan.request?.contact = $0 }, prompt: "moi@example.org", check: SystemChecks.mail(plan.request?.contact ?? ""))
            }
            switch terms {
            case .pending: EmptyView()
            case .failed(let reason): Explanation(text: reason)
            case .ready(let terms):
                if let address = terms.address {
                    AnswerRow(title: "J’accepte les conditions", symbol: "doc.text") {
                        if let page = URL(string: address) { Link("Lire", destination: page).buttonStyle(.quiet) }
                        Switch(title: "J’accepte les conditions", isOn: $hasAgreed)
                    }
                }
                if terms.wantsCustomer { customer }
            }
        } else if accounts.count > 1 {
            Field(title: "Compte") { PickerField(title: "Compte", selection: $plan.order.account, choices: accounts.map { Choice($0, $0) }) }
        }
    }

    private var customer: some View {
        HStack(spacing: 16) {
            Field(title: "Identifiant de client") { TextEntry(title: "Identifiant de client", text: Binding { plan.request?.customer ?? "" } set: { plan.request?.customer = $0 }) }.help("EAB Key ID")
            Field(title: "Sa clé") { TextEntry(title: "Sa clé", text: Binding { plan.request?.customerKey ?? "" } set: { plan.request?.customerKey = $0 }, isSecret: true) }.help("EAB HMAC key")
        }
    }

    @ViewBuilder private var details: some View {
        if plan.request != nil {
            Field(title: "Autorité") {
                VStack(spacing: 8) {
                    PickerField(title: "Autorité", selection: Binding { authorities.contains { $0.address == plan.request?.authority } ? plan.request?.authority : nil } set: { plan.request?.authority = $0 ?? "https://" }, choices: authorities.map { Choice($0.address, $0.name.contains("Staging") ? "Let’s Encrypt, pour essayer" : "Let’s Encrypt") } + [Choice(nil, "Une autre")])
                    if !authorities.contains(where: { $0.address == plan.request?.authority }) {
                        TextEntry(title: "Adresse de l’autorité", text: Binding { plan.request?.authority ?? "" } set: { plan.request?.authority = $0 }, prompt: "https://acme.example.org/directory")
                    }
                }
            }
        }
        ForEach(plan.order.domains.indices.filter { plan.order.domains[$0].proof != DomainProof.web.id }, id: \.self) { index in
            Field(title: "Preuve de \(plan.order.domains[index].name.isEmpty ? "ce domaine" : plan.order.domains[index].name) écrite ailleurs") { TextEntry(title: "Alias", text: $plan.order.domains[index].alias, prompt: "Dans son propre DNS") }.help("Alias\u{00A0}: le domaine dont le DNS peut être modifié")
        }
    }
}
