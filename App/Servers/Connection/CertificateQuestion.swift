import ProxmoxKit

/// A certificate somebody has to look at before anything secret is sent.
nonisolated struct CertificateQuestion: Hashable, Sendable {
    let certificate: PresentedCertificate
    let reason: Reason

    enum Reason: Hashable, Sendable {
        /// The first time, and the Mac does not vouch for it: Proxmox signs its own certificates.
        case unknown
        /// Somebody accepted another one: either it was renewed, or somebody stands in between.
        case replaced(CertificateFingerprint)
        /// The Mac used to vouch for this server.
        case disowned
    }

    /// `nil` when there is nothing to ask.
    ///
    /// - Parameter trust: what was decided before about this server, `nil` the first time.
    init?(_ certificate: PresentedCertificate, knowing trust: ServerTrust?) {
        self.certificate = certificate
        switch trust {
        case nil where !certificate.isTrustedBySystem: reason = .unknown
        case .system where !certificate.isTrustedBySystem: reason = .disowned
        case .pinned(let accepted) where accepted != certificate.fingerprint: reason = .replaced(accepted)
        default: return nil
        }
    }
}
