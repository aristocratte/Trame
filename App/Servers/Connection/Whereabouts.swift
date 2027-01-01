import Network
import ProxmoxKit

/// Where an address leads, and so what is worth checking when nobody answers there.
nonisolated enum Whereabouts: Hashable, Sendable {
    /// The network of the place where the server stands: one has to be there.
    case local
    /// Tailscale, which has to be on at both ends.
    case tailscale
    case elsewhere

    init(of address: ServerAddress) {
        if let number = IPv4Address(address.host) {
            self.init(Array(number.rawValue))
        } else if let number = IPv6Address(address.host) {
            let bytes = Array(number.rawValue)
            if bytes.starts(with: [0xFD, 0x7A, 0x11, 0x5C, 0xA1, 0xE0]) { self = .tailscale }
            // `fc00::/7`, what a house gives to itself, and `fe80::/10`, the cable alone.
            else { self = bytes[0] & 0xFE == 0xFC || (bytes[0] == 0xFE && bytes[1] & 0xC0 == 0x80) ? .local : .elsewhere }
        } else if address.host.hasSuffix(".ts.net") {
            self = .tailscale
        } else {
            // A name of one word is only known at home, or to Tailscale: the local advice speaks of both.
            let ending = address.host.split(separator: ".").dropFirst().last.map(String.init)
            self = ending.map { ["local", "lan", "home", "internal", "arpa"].contains($0) } ?? true ? .local : .elsewhere
        }
    }

    private init(_ bytes: [UInt8]) {
        self = switch (bytes[0], bytes[1]) {
        case (10, _), (172, 16...31), (192, 168), (169, 254): .local
        // The range the operators keep for themselves, which Tailscale uses.
        case (100, 64...127): .tailscale
        default: .elsewhere
        }
    }
}
