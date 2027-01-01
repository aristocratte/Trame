import ProxmoxKit

/// An address, and what proves that the right server answers there. A password or a token only ever goes to one of these.
nonisolated struct TrustedAddress: Hashable, Sendable {
    let address: ServerAddress
    let trust: ServerTrust
}

/// What opens a server.
nonisolated struct ServerKey: Sendable {
    let place: TrustedAddress
    let token: APIToken
}

/// What a password leads to.
nonisolated enum SignInAnswer: Sendable {
    case signedIn(APIToken)
    /// The account has a second factor. Give the code, and again as long as it is refused.
    case codeWanted(@Sendable (_ code: String) async throws(ProxmoxError) -> APIToken)
}

/// What can be asked of a server the app is not connected to. `ProxmoxDoor` is the real one.
nonisolated protocol ServerDoor: Sendable {
    /// What it shows to anybody: its certificate and its realms. Nothing secret is sent.
    func probe(_ address: ServerAddress) async throws(ProxmoxError) -> ServerProbe

    /// For when nobody answers: macOS may be keeping the app off the local network until the person allows it.
    /// Says so, waits for as long as that lasts, and comes back with `true`. `false` at once when that is not the reason.
    func waitForLocalNetwork(to address: ServerAddress, isHeldBack: @MainActor @Sendable () -> Void) async -> Bool

    /// Trades a password for a token of this Mac.
    func signIn(as user: UserID, password: String, at place: TrustedAddress) async throws(ProxmoxError) -> SignInAnswer

    /// Lets root in for what Proxmox refuses to a token. Nothing is made on the server, and what comes back is only held in memory.
    func enterAsRoot(password: String, at place: TrustedAddress) async throws(ProxmoxError) -> RootAnswer

    /// - Parameter rootPass: asked when Proxmox keeps something for root.
    func link(with key: ServerKey, rootPass: @escaping RootPass) -> any ServerLink

    /// Not every account may do it: a token does not count as its user.
    func delete(token id: String, with key: ServerKey) async throws(ProxmoxError)
}
