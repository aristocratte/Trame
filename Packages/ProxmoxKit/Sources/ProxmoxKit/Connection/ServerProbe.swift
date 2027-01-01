import Foundation

public struct ServerProbe: Sendable {
    public let certificate: PresentedCertificate
    public let realms: [Realm]

    public struct Realm: Hashable, Sendable, Identifiable {
        /// `pam`, `pve`, or the name of an LDAP, AD or OpenID realm.
        public let id: String
        public let title: String
    }
}

extension ServerAddress {
    /// Reads what a server shows before any sign-in: its certificate and its realms. Sends no credential.
    public func probe() async throws(ProxmoxError) -> ServerProbe {
        let connection = ServerConnection(.lookOnly)
        let path = "/access/domains"
        let answer = try await connection.exchange(URLRequest(url: apiRoot.appending(path: path)))
        // Proxmox gives this list to anyone, so whatever answers otherwise is something else.
        guard let domains = try Payload(answer: answer.body, to: path), let certificate = connection.gate.presented else {
            throw .notProxmox
        }
        return ServerProbe(certificate: certificate, realms: try ServerProbe.realms(in: domains))
    }
}

extension ServerProbe {
    static func realms(in domains: Payload) throws(ProxmoxError) -> [Realm] {
        try domains.elements().map(Realm.init(domain:)).sorted(using: [
            KeyPathComparator(\.rank),
            KeyPathComparator(\.id, comparator: .localizedStandard),
        ])
    }
}

extension ServerProbe.Realm {
    fileprivate init(domain: Payload) throws(ProxmoxError) {
        id = try domain["realm"].decode()
        title = try domain["comment"].decodeIfPresent() ?? id
    }

    /// The realms every Proxmox has come first.
    fileprivate var rank: Int {
        switch id {
        case "pam": 0
        case "pve": 1
        default: 2
        }
    }
}
