import ProxmoxKit
import SwiftUI

/// Is it really that server? What there is to compare, and for one that has changed, with what.
struct CertificateView: View {
    let question: CertificateQuestion

    var body: some View {
        switch question.reason {
        case .unknown:
            Field(title: "Empreinte de son certificat") { panel(question.certificate.fingerprint) }
        case .replaced(let accepted):
            VStack(alignment: .leading, spacing: 16) {
                explanation
                HStack(spacing: 10) {
                    Field(title: "Accepté") { panel(accepted, size: 11.5, color: Theme.secondary) }
                    Field(title: "Présenté maintenant") { panel(question.certificate.fingerprint, size: 11.5) }
                }
            }
        case .disowned:
            VStack(alignment: .leading, spacing: 16) {
                explanation
                Field(title: "Présenté maintenant") { panel(question.certificate.fingerprint) }
            }
        }
    }

    private var explanation: some View {
        Text(question.explanation)
            .font(.text)
            .foregroundStyle(Theme.ink)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func panel(_ fingerprint: CertificateFingerprint, size: Double = 15, color: Color = Theme.ink) -> some View {
        FingerprintGrid(fingerprint, size: size, color: color)
            .padding(.vertical, 14)
            .padding(.horizontal, size)
            .background(Theme.page, in: .rect(cornerRadius: Radius.tile))
    }
}

extension CertificateQuestion {
    var title: String {
        switch reason {
        case .unknown: "Est-ce bien votre serveur\u{00A0}?"
        case .replaced: "Le certificat a changé"
        case .disowned: "Le certificat n’est plus reconnu"
        }
    }

    /// It is one or the other, and only the person can know.
    var explanation: String {
        switch reason {
        case .unknown: ""
        case .replaced: "Il a été renouvelé sur le serveur, ou quelqu’un se fait passer pour lui.\nRien ne lui a été envoyé."
        case .disowned: "Le Mac s’en portait garant, et ne le fait plus\u{00A0}: il a expiré, ou quelqu’un se fait passer pour le serveur.\nRien ne lui a été envoyé."
        }
    }

    var symbol: String { reason == .unknown ? "lock.shield" : "exclamationmark.shield" }
    var tint: Color? { reason == .unknown ? Theme.warning : Theme.danger }
}
