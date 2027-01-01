import ProxmoxKit
import SwiftUI

/// Who holds the DNS of a domain, and what lets the server write there.
struct DNSAccessFields: View {
    @Binding var proof: DomainProof
    let providers: [DNSProvider]

    var body: some View {
        Field(title: "Qui tient ce DNS") {
            PickerField(title: "Qui tient ce DNS", selection: Binding { proof.provider } set: { proof.provider = $0; proof.secrets = [:] }, choices: [Choice(nil, "Choisir")] + DNSProvider.frenchFirst(providers).map { Choice($0.id, $0.name) })
        }
        if let provider = providers.first(where: { $0.id == proof.provider }) {
            if provider.secrets.isEmpty {
                Field(title: "Ce qu’il demande") { ParagraphEntry(title: "Ce qu’il demande", text: written, prompt: "CLE=valeur, une par ligne") }.help("Les variables de ce fournisseur dans acme.sh")
            } else {
                ForEach(provider.secrets) { secret in
                    Field(title: secret.id) { TextEntry(title: secret.id, text: Binding { proof.secrets[secret.id] ?? "" } set: { proof.secrets[secret.id] = $0.isEmpty ? nil : $0 }, prompt: secret.summary, isSecret: secret.hides) }.help(secret.summary)
                }
            }
            AnswerRow(title: "Attendre que le DNS se répande", symbol: "hourglass") {
                NumberEntry(title: "Attendre que le DNS se répande", value: Binding { Int(proof.delay.components.seconds) } set: { proof.delay = .seconds($0) }, unit: "s", range: 0...172_800).frame(width: 118)
            }
        }
    }

    /// For the providers nobody has described.
    private var written: Binding<String> {
        Binding { proof.secrets.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: "\n") } set: { text in
            proof.secrets = Dictionary(text.split(separator: "\n").map { line in
                let parts = line.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
                return (parts[0], parts.count > 1 ? parts[1] : "")
            }) { $1 }
        }
    }
}

/// Changes one that is there.
struct ProofSheet: View {
    @State var proof: DomainProof
    let link: any CertificateLink
    let save: (DomainProof) -> Void
    @State private var providers: [DNSProvider] = []

    var body: some View {
        SheetFrame(title: "Accès au DNS \(proof.id)", symbol: "key", confirmation: "Enregistrer", isReady: proof.provider != nil && !proof.secrets.isEmpty, width: 480) {
            save(proof)
        } content: {
            DNSAccessFields(proof: $proof, providers: providers)
        }
        .task { providers = (try? await link.dnsProviders()) ?? [] }
    }
}

/// Where an authority writes when something goes wrong.
struct ContactSheet: View {
    let account: CertificateAccount.ID
    let change: (String) -> Void
    @State private var contact = ""

    var body: some View {
        SheetFrame(title: "Compte \(account)", symbol: "envelope", confirmation: "Changer", isReady: SystemChecks.mail(contact) == .valid, width: 440) {
            change(contact)
        } content: {
            Field(title: "Nouvelle adresse électronique") { CheckedEntry(title: "Adresse électronique", text: $contact, prompt: "moi@example.org", check: SystemChecks.mail(contact)) }
        }
    }
}

nonisolated extension DNSProvider.Secret {
    /// An address or a name is easier to check when it can be read.
    fileprivate var hides: Bool { id.contains(/(?i)key|token|secret|pass|pw|_a[ks]$|_ck$/) }
}

nonisolated extension DNSProvider {
    /// Those people have most often around here, then all of them.
    static func frenchFirst(_ providers: [DNSProvider]) -> [DNSProvider] {
        let usual = ["ovh", "cf", "gandi_livedns", "infomaniak", "ionos", "scaleway", "duckdns", "desec"]
        return usual.compactMap { id in providers.first { $0.id == id } } + providers.filter { !usual.contains($0.id) }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
