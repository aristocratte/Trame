import Foundation

/// Talks to one Proxmox VE server with an API token.
///
/// What it can do is declared next to what it returns, in `Cluster`, `Machines`, `History` and `Tasks`.
public struct ProxmoxClient: Sendable {
    let api: ProxmoxAPI
}

extension ProxmoxClient {
    /// - Parameter rootPass: the way to root, for the few calls Proxmox refuses to any token.
    public init(address: ServerAddress, trust: ServerTrust, token: APIToken, rootPass: RootPass? = nil) {
        self.init(api: ProxmoxAPI(address: address, trust: trust, credential: .token(token), rootPass: rootPass))
    }
}
