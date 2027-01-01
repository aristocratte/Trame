import Network
import ProxmoxKit

/// Over the network, through `ProxmoxKit`.
nonisolated struct ProxmoxDoor: ServerDoor {
    let mac: ThisMac

    func probe(_ address: ServerAddress) async throws(ProxmoxError) -> ServerProbe {
        try await address.probe()
    }

    func signIn(as user: UserID, password: String, at place: TrustedAddress) async throws(ProxmoxError) -> SignInAnswer {
        let signIn = SignIn(address: place.address, trust: place.trust)
        let (name, comment) = (mac.tokenName(for: user), mac.comment)
        switch try await signIn.begin(user: user, password: password) {
        case .ready(let session):
            return .signedIn(try await signIn.createToken(named: name, comment: comment, in: session))
        case .codeRequired(let challenge):
            return .codeWanted { code throws(ProxmoxError) in
                try await signIn.createToken(named: name, comment: comment, in: signIn.confirm(challenge, code: code))
            }
        }
    }

    func enterAsRoot(password: String, at place: TrustedAddress) async throws(ProxmoxError) -> RootAnswer {
        let signIn = SignIn(address: place.address, trust: place.trust)
        return switch try await signIn.begin(user: UserID(name: "root", realm: "pam"), password: password) {
        case .ready(let session): .entered(session)
        case .codeRequired(let challenge): .codeWanted { code throws(ProxmoxError) in try await signIn.confirm(challenge, code: code) }
        }
    }

    func link(with key: ServerKey, rootPass: @escaping RootPass) -> any ServerLink { client(with: key, rootPass: rootPass) }

    func delete(token id: String, with key: ServerKey) async throws(ProxmoxError) {
        try await client(with: key).delete(token: id)
    }

    private func client(with key: ServerKey, rootPass: RootPass? = nil) -> ProxmoxClient {
        ProxmoxClient(address: key.place.address, trust: key.place.trust, token: key.token, rootPass: rootPass)
    }

    /// macOS asks the person at the first attempt, and may turn it down before they have answered: the first address ever typed would look dead.
    /// Only a connection of the Network framework says why it waits, and it goes through by itself once the answer is yes.
    func waitForLocalNetwork(to address: ServerAddress, isHeldBack: @MainActor @Sendable () -> Void) async -> Bool {
        guard let port = NWEndpoint.Port(rawValue: UInt16(address.port)) else { return false }
        let connection = NWConnection(host: .init(address.host), port: port, using: .tcp)
        let states = AsyncStream<NWConnection.State> { states in
            connection.stateUpdateHandler = { states.yield($0) }
            states.onTermination = { _ in connection.cancel() }
        }
        // A host that is off says nothing for a minute. What macOS has to say comes at once.
        let limit = Task {
            try await Task.sleep(for: .seconds(1.5))
            connection.cancel()
        }
        defer { limit.cancel() }
        connection.start(queue: .global(qos: .userInitiated))

        var wasHeldBack = false
        for await state in states {
            switch state {
            case .waiting where connection.currentPath?.unsatisfiedReason == .localNetworkDenied:
                limit.cancel()
                wasHeldBack = true
                await isHeldBack()
            case .setup, .preparing: continue
            case .ready: return wasHeldBack
            default: return false
            }
        }
        return false
    }
}
