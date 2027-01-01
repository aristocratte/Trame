import ProxmoxKit

/// A server of the list, and whether it is open.
struct KnownServer: Identifiable {
    var saved: SavedServer
    var access: Access

    var id: SavedServer.ID { saved.id }

    enum Access {
        /// The Keychain has not answered yet.
        case opening
        case open(ServerSession)
        /// The Keychain has no secret for it any more.
        case secretGone
        /// The Keychain did not give the secret. It may the next time.
        case withheld(VaultRefusal)
    }

    /// Why nothing can be read from a server, and so what it takes to open it again.
    enum Closure: Hashable {
        case secretGone
        case withheld(VaultRefusal)
        /// Its token was deleted, or has expired.
        case tokenRefused
        case certificate(CertificateQuestion)
    }

    /// `nil` when it is open, or about to be. A server that is out of reach for a while is not closed: it is asked again every few seconds.
    var closure: Closure? {
        switch access {
        case .opening: return nil
        case .secretGone: return .secretGone
        case .withheld(let refusal): return .withheld(refusal)
        case .open(let session):
            switch session.failure {
            case .signInRefused: return .tokenRefused
            case .untrustedCertificate(let certificate): return CertificateQuestion(certificate, knowing: saved.trust).map(Closure.certificate)
            default: return nil
            }
        }
    }

    /// As long as nothing keeps it closed.
    var session: ServerSession? {
        if case .open(let session) = access, closure == nil { session } else { nil }
    }
}
