import Foundation
import Security
import Synchronization

/// Judges a server's certificate during the TLS handshake, before any byte of a request leaves the Mac.
final class CertificateGate: NSObject, URLSessionTaskDelegate {
    enum Rule: Sendable {
        /// Takes any certificate, to see which one is there. Nothing secret may follow.
        case lookOnly
        case require(ServerTrust)
    }

    private let rule: Rule
    private let latest = Mutex<PresentedCertificate?>(nil)

    init(rule: Rule) {
        self.rule = rule
    }

    /// The last certificate the server showed, accepted or not.
    var presented: PresentedCertificate? { latest.withLock { $0 } }

    /// The same one, if it was turned away.
    var refused: PresentedCertificate? { presented.flatMap { accepts($0) ? nil : $0 } }

    private func accepts(_ certificate: PresentedCertificate) -> Bool {
        switch rule {
        case .lookOnly: true
        case .require(let trust): trust.accepts(certificate)
        }
    }

    /// Judges the chain a server shows during a handshake, whoever conducts it.
    func admits(_ chain: SecTrust) -> Bool {
        // To judge a chain, macOS looks for missing issuers on the network, for seconds when they cannot be reached.
        // A pinned certificate is only compared.
        if case .require(.pinned) = rule { SecTrustSetNetworkFetchAllowed(chain, false) }

        guard let certificate = PresentedCertificate(chain) else { return false }
        latest.withLock { $0 = certificate }
        return accepts(certificate)
    }

    func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping @Sendable (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust else {
            return completionHandler(.performDefaultHandling, nil)
        }
        if let trust = challenge.protectionSpace.serverTrust, admits(trust) {
            completionHandler(.useCredential, URLCredential(trust: trust))
        } else {
            completionHandler(.cancelAuthenticationChallenge, nil)
        }
    }

    /// The API never redirects. Following one could take a session cookie to another host.
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

extension PresentedCertificate {
    fileprivate init?(_ trust: SecTrust) {
        guard let leaf = (SecTrustCopyCertificateChain(trust) as? [SecCertificate])?.first else { return nil }
        var commonName: CFString?
        SecCertificateCopyCommonName(leaf, &commonName)
        self.init(
            fingerprint: CertificateFingerprint(certificate: SecCertificateCopyData(leaf) as Data),
            commonName: commonName as String?,
            isTrustedBySystem: SecTrustEvaluateWithError(trust, nil)
        )
    }
}
