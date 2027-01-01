import Foundation

public enum ProxmoxError: Error, Hashable, Sendable {
    /// No answer: wrong address, machine off, VPN down.
    case unreachable(String)
    /// The certificate is neither valid for macOS nor the one that was accepted.
    case untrustedCertificate(PresentedCertificate)
    /// Something answered, and it is not a Proxmox VE API.
    case notProxmox
    /// Wrong password, wrong code, or token deleted on the server.
    case signInRefused
    /// The account is valid but lacks a privilege. Carries Proxmox's own message.
    case forbidden(String)
    /// Proxmox only takes this from `root@pam` signed in with his password: no token will do, not even one of his. Carries its own message.
    ///
    /// It looks at that first: nothing has been done.
    case rootOnly(String)
    /// Proxmox refused the request. Carries its own message.
    case rejected(String)
    /// Proxmox answered with a shape this version of the app does not understand.
    case unexpectedResponse(String)
    case cancelled
}
