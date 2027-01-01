import CryptoKit
import Foundation

/// SHA-256 of a server's leaf certificate, the value Proxmox shows in its own interface.
public struct CertificateFingerprint: Hashable, Codable, Sendable, CustomStringConvertible {
    private let bytes: Data

    init(certificate der: Data) {
        bytes = Data(SHA256.hash(data: der))
    }

    /// `AB:CD:EF:…`, 32 pairs.
    public var description: String {
        bytes.map { String(format: "%02X", $0) }.joined(separator: ":")
    }
}

/// How the app decides that it is talking to the right machine.
public enum ServerTrust: Hashable, Codable, Sendable {
    /// macOS validates the certificate chain.
    case system
    /// The person accepted this exact certificate. Any other one is refused.
    case pinned(CertificateFingerprint)

    func accepts(_ certificate: PresentedCertificate) -> Bool {
        switch self {
        case .system: certificate.isTrustedBySystem
        case .pinned(let fingerprint): certificate.fingerprint == fingerprint
        }
    }
}

public struct PresentedCertificate: Hashable, Sendable {
    public let fingerprint: CertificateFingerprint
    public let commonName: String?
    public let isTrustedBySystem: Bool

    /// The rule to store once the person has accepted this certificate.
    public var trust: ServerTrust {
        isTrustedBySystem ? .system : .pinned(fingerprint)
    }
}
