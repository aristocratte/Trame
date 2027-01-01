import Foundation

/// The HTTPS session with one server. It closes when its last holder lets go of it.
final class ServerConnection: Sendable {
    let gate: CertificateGate
    private let session: URLSession

    init(_ rule: CertificateGate.Rule, configuration: URLSessionConfiguration = .proxmox) {
        gate = CertificateGate(rule: rule)
        session = URLSession(configuration: configuration, delegate: gate, delegateQueue: nil)
    }

    deinit {
        // Until then the session keeps itself and its delegate alive.
        session.finishTasksAndInvalidate()
    }

    /// - Parameter dispatch: follows the body, for a file that takes a while to send.
    func exchange(_ request: URLRequest, following dispatch: FileDispatch? = nil) async throws(ProxmoxError) -> (body: Data, httpStatus: Int) {
        let answer: (body: Data, response: URLResponse)
        do {
            answer = try await session.data(for: request, delegate: dispatch)
        } catch {
            throw reason(for: error)
        }
        guard let response = answer.response as? HTTPURLResponse else { throw .notProxmox }
        return (answer.body, response.statusCode)
    }

    private func reason(for error: any Error) -> ProxmoxError {
        if Task.isCancelled { return .cancelled }
        // Refusing a certificate also ends as a cancellation, one that nobody asked for.
        if (error as? URLError)?.code == .cancelled, let certificate = gate.refused {
            return .untrustedCertificate(certificate)
        }
        return .unreachable(error.localizedDescription)
    }
}

extension URLSessionConfiguration {
    /// Remembers nothing from one request to the next: no cookie, no cache, no credential.
    static var proxmox: URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 10
        configuration.waitsForConnectivity = false
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        configuration.urlCredentialStorage = nil
        return configuration
    }
}
