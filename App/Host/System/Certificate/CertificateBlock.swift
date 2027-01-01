import ProxmoxKit
import SwiftUI

/// The certificate visitors get, and how to get a better one.
struct CertificateBlock: View {
    /// All that is known of the certificates of a host.
    nonisolated struct Standing: Sendable {
        let certificates: [HostCertificate]
        let order: CertificateOrder
        let accounts: [CertificateAccount.ID]
        let proofs: [DomainProof]
    }

    let host: Host
    @State private var desk: SystemDesk<Standing>
    @State private var sheet: Sheet?
    @State private var question: Question?

    private enum Sheet: Identifiable {
        case own(chain: String, key: String)
        case order(OrderPlan)
        case contact(CertificateAccount.ID)
        case proof(DomainProof)

        var id: String {
            switch self {
            case .own: "own"
            case .order: "order"
            case .contact(let account): "contact \(account)"
            case .proof(let proof): "proof \(proof.id)"
            }
        }
    }

    private enum Question: Hashable, Identifiable {
        case renew, revoke, remove
        case close(CertificateAccount.ID)
        case forget(DomainProof.ID)
        var id: Self { self }
    }

    init(host: Host) {
        self.host = host
        _desk = State(initialValue: SystemDesk(host) { link, node throws(ProxmoxError) in
            // The last two only serve to order one: whoever may not see them still sees the certificate.
            Standing(certificates: try await link.certificates(of: node), order: try await link.certificateOrder(of: node), accounts: (try? await link.certificateAccounts()) ?? [], proofs: (try? await link.domainProofs()) ?? [.web])
        })
    }

    var body: some View {
        DeskBlock(title: "Certificat", desk: desk) { standing in
            if let shown = standing.certificates.shown {
                OptionGrid(minimum: 280) {
                    FactRow(title: "Pour", symbol: "globe") { Text(shown.subject) }.help(shown.names.joined(separator: "\n"))
                    FactRow(title: "Garanti par", symbol: "checkmark.seal") { Text(shown.isOwn ? shown.issuer : "Proxmox lui-même") }.help(shown.isOwn ? "" : "Les navigateurs ne le connaissent pas, et préviennent")
                    FactRow(title: "Jusqu’au", symbol: "calendar") { StateText(text: shown.ends.inFull, color: shown.color) }
                }
            }
        } actions: { standing in
            Button("Let’s Encrypt") { sheet = .order(OrderPlan(standing)) }.buttonStyle(.secondary)
            menu(standing)
                .popover(item: $question, arrowEdge: .bottom) { confirmation($0) }
        }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .own(let chain, let key):
                OwnCertificateSheet(chain: chain, key: key, canKeepKey: desk.reading.value?.certificates.contains(where: \.isOwn) == true) { chain, key in
                    desk.ask("Mise en place", correct: { self.sheet = .own(chain: chain, key: key) }) { link, node throws(ProxmoxError) in try await link.install(certificate: chain, key: key.isEmpty ? nil : key, on: node) }
                }
            case .order(let plan): OrderSheet(plan: plan, accounts: desk.reading.value?.accounts ?? [], proofs: desk.reading.value?.proofs ?? [.web], link: host.link.system, send: send)
            case .contact(let account): ContactSheet(account: account) { contact in desk.follow("Modification du compte") { link, _ throws(ProxmoxError) in try await link.change(contact: contact, of: account) } }
            case .proof(let proof):
                ProofSheet(proof: proof, link: host.link.system) { typed in
                    desk.ask(correct: { self.sheet = .proof(typed) }) { link, _ throws(ProxmoxError) in try await link.save(typed, isNew: false) }
                }
            }
        }
    }

    private func menu(_ standing: Standing) -> some View {
        let isOwn = standing.certificates.contains(where: \.isOwn)
        let isOrdered = isOwn && !standing.order.domains.isEmpty
        return IconMenu(title: "Autres actions") {
            CommandItem(title: "Mettre le mien…", symbol: "square.and.arrow.up") { sheet = .own(chain: "", key: "") }
            if isOrdered {
                CommandItem(title: "Renouveler maintenant…", symbol: "arrow.clockwise") { question = .renew }
                CommandItem(title: "Révoquer…", symbol: "xmark.seal") { question = .revoke }
            }
            CommandItem(title: "Revenir à celui de Proxmox…", symbol: "arrow.uturn.backward", obstacle: isOwn ? nil : "C’est déjà le cas") { question = .remove }
            if !standing.accounts.isEmpty {
                Divider()
                ForEach(standing.accounts, id: \.self) { account in
                    Menu("Compte \(account)") {
                        Button("Changer d’adresse…") { sheet = .contact(account) }
                        Button("Fermer…") { question = .close(account) }
                    }
                }
            }
            ForEach(standing.proofs.filter { $0.provider != nil }) { proof in
                Menu("Accès au DNS \(proof.id)") {
                    Button("Modifier…") { sheet = .proof(proof) }
                    Button("Supprimer…") { question = .forget(proof.id) }
                }
            }
        }
    }

    private func confirmation(_ question: Question) -> some View {
        let back = "Les navigateurs préviendront à nouveau, et Trame demandera de reconnaître le certificat de Proxmox."
        return switch question {
        case .renew: Confirmation(question: "Renouveler le certificat\u{00A0}?", consequence: "Proxmox le fait de lui-même un mois avant la fin. Trame demandera de reconnaître le nouveau.", confirmation: "Renouveler") { desk.follow("Renouvellement du certificat") { link, node throws(ProxmoxError) in try await link.renewCertificate(of: node) } }
        case .revoke: Confirmation(question: "Révoquer le certificat\u{00A0}?", consequence: "Il ne vaudra plus rien, nulle part. \(back)", confirmation: "Révoquer") { desk.follow("Révocation du certificat") { link, node throws(ProxmoxError) in try await link.revokeCertificate(of: node) } }
        case .remove: Confirmation(question: "Revenir au certificat de Proxmox\u{00A0}?", consequence: back, confirmation: "Revenir") { desk.ask { link, node throws(ProxmoxError) in try await link.removeCertificate(of: node) } }
        case .close(let account): Confirmation(question: "Fermer le compte \(account)\u{00A0}?", consequence: "L’autorité l’oublie pour de bon. Les certificats qu’il a obtenus ne se renouvelleront plus.", confirmation: "Fermer") { desk.follow("Fermeture du compte") { link, _ throws(ProxmoxError) in try await link.close(account) } }
        case .forget(let proof): Confirmation(question: "Supprimer l’accès au DNS \(proof)\u{00A0}?", consequence: "Les domaines qu’il prouve ne pourront plus être renouvelés.", confirmation: "Supprimer") { desk.ask { link, _ throws(ProxmoxError) in try await link.delete(proof) } }
        }
    }

    /// Everything the order needs is made on the way.
    private func send(_ typed: OrderPlan) {
        let known = Set(desk.reading.value?.proofs.map(\.id) ?? [])
        let plan = typed.named(besides: known)
        desk.ask("Commande du certificat", correct: { retry(plan) }) { [session = host.session] link, node throws(ProxmoxError) in
            if let request = plan.request { try await session.end(of: link.open(request)) }
            for proof in plan.drafts { try await link.save(proof, isNew: true) }
            try await link.write(plan.order, of: node)
            try await session.end(of: link.orderCertificate(for: node))
        }
    }

    /// What was made before it failed is there, and need not be made again.
    private func retry(_ plan: OrderPlan) {
        guard let standing = desk.reading.value else { return }
        var left = plan
        left.drafts.removeAll { draft in standing.proofs.contains { $0.id == draft.id } }
        if let request = plan.request, standing.accounts.contains(request.name) { (left.request, left.order.account) = (nil, request.name) }
        // Its file may have been written since it was read.
        left.order = CertificateOrder(account: left.order.account, domains: left.order.domains)
        sheet = .order(left)
    }
}

nonisolated extension HostCertificate {
    /// One that is renewed by itself has been for a month when it comes this close.
    var color: Color { ends < .now ? Theme.danger : ends.timeIntervalSinceNow < 14 * 86_400 ? Theme.warning : Theme.good }
}
