import Foundation
import Network
import ProxmoxKit

/// Why Proxmox would turn down what has been typed.
nonisolated struct Fault: Error, Equatable {
    let reason: String

    init(_ reason: String) { self.reason = reason }

    /// `nil` when nothing is wrong.
    static func found(in check: () throws(Fault) -> Void) -> String? {
        do { try check() } catch { return error.reason }
        return nil
    }
}

/// One address, or a network: `192.168.1.42`, `10.0.0.0/8`, `2001:db8::/32`.
nonisolated struct AddressRange: Hashable {
    /// 4 of them, or 16.
    let bytes: [UInt8]
    /// `nil` for a single address.
    let prefix: Int?

    init(_ text: some StringProtocol) throws(Fault) {
        let halves = String(text).split(separator: "/" as Character, maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        guard let bytes = Self.bytes(of: halves[0]) else { throw Fault("\(text) n’est pas une adresse") }
        guard halves.count == 2 else {
            (self.bytes, prefix) = (bytes, nil)
            return
        }
        guard let prefix = Int(halves[1]), (0...bytes.count * 8).contains(prefix) else { throw Fault("Après /, un nombre de 0 à \(bytes.count * 8)") }
        // Proxmox turns down a network written from one of its machines, `192.168.1.155/24`.
        self.bytes = Self.network(of: bytes, prefix: prefix)
        self.prefix = prefix
    }

    /// Whether the other one is wholly inside.
    func contains(_ other: AddressRange) -> Bool {
        let (length, otherLength) = (prefix ?? bytes.count * 8, other.prefix ?? other.bytes.count * 8)
        return bytes.count == other.bytes.count && length <= otherLength && bytes == Self.network(of: other.bytes, prefix: length)
    }

    /// What is left of an address when only its first bits count.
    private static func network(of bytes: [UInt8], prefix: Int) -> [UInt8] {
        bytes.enumerated().map { index, byte in
            let kept = min(8, max(0, prefix - index * 8))
            return byte & UInt8(truncatingIfNeeded: 0xFF << (8 - kept))
        }
    }

    /// As Proxmox writes it.
    var text: String {
        let address = bytes.count == 4 ? bytes.map(String.init).joined(separator: ".") : IPv6Address(Data(bytes)).map { "\($0)" } ?? ""
        return prefix.map { "\(address)/\($0)" } ?? address
    }

    private static func bytes(of text: String) -> [UInt8]? {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        let numbers = parts.compactMap { part in UInt8(part).flatMap { String($0) == part ? $0 : nil } }
        if parts.count == 4, numbers.count == 4 { return numbers }
        guard text.contains(":"), !text.contains("%") else { return nil }
        return IPv6Address(text).map { Array($0.rawValue) }
    }
}

/// Where a rule applies, the way Proxmox writes it: `192.168.1.0/24`, `10.0.0.1-10.0.0.9`, `bureau`, `+maison`.
nonisolated enum AddressText {
    /// - Returns: what to send.
    static func inRule(_ typed: String) throws(Fault) -> String {
        let text = typed.trimmingCharacters(in: .whitespaces)
        if text.isEmpty { throw Fault("Il manque l’adresse") }
        if isNamed(text) { return text }

        let parts = text.split(separator: ",", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        if parts.contains("") { throw Fault("Il manque une adresse avant ou après une virgule") }
        if parts.contains(where: { $0.contains("-") }) {
            guard parts.count == 1 else { throw Fault("Une plage d’adresses s’écrit seule") }
            return try range(parts[0])
        }
        var found: [AddressRange] = []
        for part in parts { found.append(try AddressRange(part)) }
        guard Set(found.map(\.bytes.count)).count == 1 else { throw Fault("IPv4 et IPv6 ne se mélangent pas") }
        return found.map(\.text).joined(separator: ",")
    }

    /// What a name stands for: one address or one network.
    static func named(_ typed: String) throws(Fault) -> String {
        try AddressRange(typed.trimmingCharacters(in: .whitespaces)).text
    }

    /// What goes in a set: one address, one network, or the name of one.
    static func inSet(_ typed: String) throws(Fault) -> String {
        let text = typed.trimmingCharacters(in: .whitespaces)
        return isName(text) ? text : try named(text)
    }

    private static func range(_ text: String) throws(Fault) -> String {
        let ends = text.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        let (first, last) = (try AddressRange(ends[0]), try AddressRange(ends[1]))
        guard first.prefix == nil, last.prefix == nil else { throw Fault("Une plage va d’une adresse à une autre, sans /") }
        guard first.bytes.count == last.bytes.count else { throw Fault("IPv4 et IPv6 ne se mélangent pas") }
        guard !last.bytes.lexicographicallyPrecedes(first.bytes) else { throw Fault("La plage finit avant de commencer") }
        return "\(first.text)-\(last.text)"
    }

    /// Whether it stands for addresses saved somewhere: `bureau`, `+maison`.
    static func isNamed(_ text: String) -> Bool { isName(text.hasPrefix("+") ? String(text.dropFirst()) : text) }

    /// `bureau`, or `guest/bureau` and `dc/bureau` when Proxmox says whose it is.
    private static func isName(_ text: String) -> Bool {
        text.wholeMatch(of: /(guest\/|dc\/)?[A-Za-z][A-Za-z0-9_\-]+/) != nil
    }

    /// In a sentence: `maison`, `10.0.0.1 à 10.0.0.9`, `10.0.0.1 et 10.0.0.2`.
    static func spoken(_ text: String) -> String {
        let name = text.hasPrefix("+") ? String(text.dropFirst()) : text
        if isName(name) { return name.split(separator: "/").last.map(String.init) ?? name }
        return text.replacing("-", with: " à ").spokenList
    }
}

/// `22`, `80,443`, `8000:8100`, or a service as the server names it: `ssh`.
nonisolated enum PortText {
    /// Whether a protocol has ports at all.
    static func areUsed(by transport: String?) -> Bool {
        ["tcp", "udp", "udplite", "sctp", "dccp", "6", "17", "136", "132", "33"].contains(transport ?? "")
    }

    /// - Returns: what to send. Empty: every port.
    static func checked(_ typed: String) throws(Fault) -> String {
        let text = typed.trimmingCharacters(in: .whitespaces)
        if text.isEmpty { return "" }
        var (parts, count) = ([String](), 0)
        for part in text.split(separator: ",", omittingEmptySubsequences: false).map({ $0.trimmingCharacters(in: .whitespaces) }) {
            // People also write a range with a dash.
            if let range = part.wholeMatch(of: /(\d+)\s*[:\-]\s*(\d+)/) {
                let (first, last) = (try port(range.1), try port(range.2))
                guard first <= last else { throw Fault("La plage finit avant de commencer") }
                parts.append("\(first):\(last)")
                count += 2
            } else if part.wholeMatch(of: /[a-z][a-z0-9\-]*/) != nil {
                parts.append(part)
            } else {
                parts.append(String(try port(part)))
                count += 1
            }
        }
        guard count <= 15 else { throw Fault("15 ports au plus, et une plage compte pour deux") }
        return parts.joined(separator: ",")
    }

    private static func port(_ text: some StringProtocol) throws(Fault) -> Int {
        if text.isEmpty { throw Fault("Il manque un port avant ou après une virgule") }
        guard text.allSatisfy(\.isNumber) else { throw Fault("\(text) n’est pas un port") }
        guard let port = Int(text), port <= 65535 else { throw Fault("Les ports vont de 0 à 65535") }
        return port
    }

    /// Whether a port is one of these. Of names, only a few are known here: the server has its own list.
    static func covers(_ text: String, _ port: Int) -> Guess {
        let names = ["ssh": 22, "http": 80, "https": 443, "domain": 53]
        return text.split(separator: ",").map { part in
            let ends = part.split(separator: ":").compactMap { Int($0) }
            if let first = ends.first, let last = ends.last { return Guess(first <= port && port <= last) }
            return names[String(part)].map { Guess($0 == port) } ?? .unsure
        }.max() ?? .no
    }

    /// In a sentence: `80 et 443`, `8000 à 8100`.
    static func spoken(_ text: String) -> String { text.replacing(":", with: " à ").spokenList }
}

nonisolated extension String {
    /// `80,443,8080` read aloud: `80, 443 et 8080`.
    fileprivate var spokenList: String {
        split(separator: ",").map(String.init).formatted(.list(type: .and).locale(.french))
    }
}

/// A name for addresses: `bureau`.
nonisolated enum NameText {
    static func checked(_ typed: String, unlike others: [String]) throws(Fault) -> String {
        let name = typed.trimmingCharacters(in: .whitespaces)
        guard name.wholeMatch(of: /[A-Za-z][A-Za-z0-9_\-]{1,63}/) != nil else {
            throw Fault("Une lettre d’abord, puis des lettres, des chiffres, - ou _")
        }
        guard !others.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) else { throw Fault("\(name) existe déjà") }
        return name
    }
}

/// The name of a security group: `web`.
nonisolated enum GroupText {
    static func checked(_ typed: String, unlike others: [String]) throws(Fault) -> String {
        let name = try NameText.checked(typed, unlike: others)
        guard name.count <= 18 else { throw Fault("18 lettres au plus") }
        return name
    }
}
