import ProxmoxKit

/// Where the secrets of the tokens are. `LoginKeychain` is the real one.
nonisolated protocol SecretVault: Sendable {
    /// `nil` when there is none.
    func secret(of server: SavedServer.ID) async throws(VaultRefusal) -> String?
    /// Takes the place of the one that was there.
    func keep(_ token: APIToken, of server: SavedServer.ID) async throws(VaultRefusal)
    /// Says nothing when there was none.
    func erase(_ server: SavedServer.ID) async throws(VaultRefusal)
}

/// Why the Keychain did not do what it was asked. It may the next time.
nonisolated enum VaultRefusal: Error, Hashable, Sendable {
    case locked
    /// Somebody said no when macOS asked.
    case denied
    /// In the words of macOS.
    case failed(String)

    var explanation: String {
        switch self {
        case .locked: "Le trousseau est verrouillé."
        case .denied: "Le trousseau n’a pas été ouvert à Trame."
        case .failed(let reason): "Le trousseau a refusé\u{00A0}: \(reason)"
        }
    }
}
