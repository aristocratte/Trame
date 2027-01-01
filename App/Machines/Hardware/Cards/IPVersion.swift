import Network
import ProxmoxKit

/// The two versions of IP, and what can be said of an address of each while it is being typed.
nonisolated enum IPVersion: Hashable, Sendable {
    case four, six

    /// Where Proxmox writes the address of a card, and its way out of the network.
    func address(of slot: String, in kind: Machine.Kind) -> Setting<String> { self == .four ? .address(of: slot, in: kind) : .address6(of: slot, in: kind) }
    func gateway(of slot: String, in kind: Machine.Kind) -> Setting<String> { self == .four ? .gateway(of: slot, in: kind) : .gateway6(of: slot, in: kind) }

    /// An address with the length of its network: `192.168.1.74/24`, `2001:db8::5/64`.
    func check(address text: String) -> TypingCheck {
        if text.isEmpty { return .empty }
        let halves = text.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        let address = check(host: halves[0])
        guard halves.count == 2 else {
            return address == .valid ? .unfinished("Ajoutez le masque, par exemple \(self == .four ? "/24" : "/64")") : address
        }
        guard address == .valid else {
            if case .wrong = address { return address }
            return .wrong("L’adresse n’est pas complète")
        }
        return check(length: halves[1], of: halves[0])
    }

    /// An address alone: `192.168.1.1`.
    func check(host text: String) -> TypingCheck {
        if text.isEmpty { return .empty }
        return self == .four ? Self.checkFour(text) : Self.checkSix(text)
    }

    /// Proxmox takes no network larger than /8.
    private func check(length text: String, of address: String) -> TypingCheck {
        let longest = self == .four ? 32 : 128
        let expected = "Le masque va de /8 à /\(longest)"
        if text.isEmpty { return .unfinished(expected) }
        guard text.allSatisfy(\.isASCIIDigit), let length = Int(text), length > 0, length <= longest else { return .wrong(expected) }
        // `/2` can become `/24`, `/4` cannot become anything.
        if length < 8 { return length * 10 <= longest ? .unfinished(expected) : .wrong(expected) }
        guard self == .four, length < 31, let network = IPv4Network(address: address, length: length) else { return .valid }
        if network.host == 0 { return .wrong("C’est l’adresse du réseau lui-même") }
        if network.host == network.last { return .wrong("C’est l’adresse de diffusion du réseau") }
        return .valid
    }

    private static func checkFour(_ text: String) -> TypingCheck {
        guard text.allSatisfy({ $0.isASCIIDigit || $0 == "." }) else { return .wrong("Des chiffres et des points seulement") }
        let numbers = text.split(separator: ".", omittingEmptySubsequences: false)
        if let excess = numbers.first(where: { $0.count > 3 || Int($0) ?? 0 > 255 }) { return .wrong("\(excess) dépasse 255") }
        if numbers.count > 4 || numbers.dropLast().contains(where: \.isEmpty) { return .wrong("Quatre nombres séparés par des points") }
        if numbers.contains(where: { $0.count > 1 && $0.hasPrefix("0") }) { return .wrong("Pas de zéro devant un nombre") }
        return numbers.count == 4 && numbers[3] != "" ? .valid : .unfinished("Quatre nombres séparés par des points")
    }

    private static func checkSix(_ text: String) -> TypingCheck {
        guard text.allSatisfy({ $0.isASCIIHexDigit || $0 == ":" }) else { return .wrong("Des chiffres, des lettres de a à f et des deux-points") }
        let groups = text.split(separator: ":")
        if groups.contains(where: { $0.count > 4 }) { return .wrong("Quatre caractères au plus entre deux-points") }
        if groups.count > 8 { return .wrong("Huit groupes au plus") }
        if text.contains(":::") || text.ranges(of: "::").count > 1 { return .wrong("«\u{00A0}::\u{00A0}» ne sert qu’une fois") }
        return IPv6Address(text) != nil ? .valid : .unfinished("L’adresse n’est pas complète")
    }
}

/// `192.168.1.74/24`: the machine 74 of the network 192.168.1.0.
nonisolated struct IPv4Network: Hashable, Sendable {
    /// The part of the address that belongs to the machine.
    let host: UInt32
    /// The highest one, that reaches everybody.
    let last: UInt32
    private let network: UInt32

    init?(address: String, length: Int) {
        guard let value = Self.value(of: address), (0...32).contains(length) else { return nil }
        last = length == 0 ? .max : (1 << (32 - length)) - 1
        (host, network) = (value & last, value & ~last)
    }

    /// `192.168.1.74/24`
    init?(_ text: String) {
        let halves = text.split(separator: "/")
        guard halves.count == 2, let length = Int(halves[1]) else { return nil }
        self.init(address: String(halves[0]), length: length)
    }

    func contains(_ address: String) -> Bool {
        Self.value(of: address).map { $0 & ~last == network } ?? false
    }

    private static func value(of address: String) -> UInt32? {
        guard IPVersion.four.check(host: address) == .valid else { return nil }
        return address.split(separator: ".").compactMap { UInt32($0) }.reduce(0) { $0 << 8 | $1 }
    }
}
