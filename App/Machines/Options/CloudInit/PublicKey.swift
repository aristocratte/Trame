import CryptoKit
import Foundation

/// A key that opens the machine, as OpenSSH writes its public half: `ssh-ed25519 AAAAC3Nz… aris@macbook`.
nonisolated struct PublicKey: Hashable, Sendable {
    let algorithm: String
    /// What the middle of the line says once decoded.
    let blob: Data
    /// Whose it is, when somebody wrote it down.
    let comment: String

    /// `nil` for a private key, half a key, or anything else.
    init?(_ line: String) {
        let words = line.split(maxSplits: 2, whereSeparator: \.isWhitespace).map(String.init)
        guard words.count > 1, let blob = Data(base64Encoded: words[1]), let parts = Self.parts(of: blob) else { return nil }
        // The key says again what it is. One that was cut on the way here does not hold together.
        guard parts.count > 1, String(decoding: parts[0], as: UTF8.self) == words[0], Self.names.contains(where: { words[0].hasPrefix($0.start) }) else { return nil }
        (algorithm, self.blob, comment) = (words[0], blob, words.count > 2 ? words[2].trimmingCharacters(in: .whitespaces) : "")
    }

    /// `Ed25519`, `RSA 4096`, `ECDSA 256`.
    var kind: String {
        let name = Self.names.first { algorithm.hasPrefix($0.start) }?.name ?? algorithm
        switch algorithm {
        case "ssh-rsa":
            // The last part is the modulus. A zero goes first when it would look negative otherwise.
            let modulus = Self.parts(of: blob)?.last?.drop { $0 == 0 } ?? Data()
            return "\(name) \(modulus.count * 8 - (modulus.first?.leadingZeroBitCount ?? 0))"
        case _ where algorithm.contains("nistp"):
            return "\(name) \(algorithm.split(separator: "@")[0].suffix(3))"
        default: return name
        }
    }

    /// `SHA256:…`, as `ssh-keygen -l` shows it.
    var fingerprint: String {
        "SHA256:" + Data(SHA256.hash(data: blob)).base64EncodedString().replacing("=", with: "")
    }

    /// Those that begin alike go from the longest to the shortest.
    private static let names = [
        (start: "ssh-ed25519", name: "Ed25519"), (start: "ssh-rsa", name: "RSA"), (start: "ecdsa-sha2-", name: "ECDSA"),
        (start: "sk-ssh-ed25519", name: "Ed25519 sur clé de sécurité"), (start: "sk-ecdsa-sha2-", name: "ECDSA sur clé de sécurité"), (start: "ssh-dss", name: "DSA"),
    ]

    /// Each part comes after its length, on four bytes.
    private static func parts(of blob: Data) -> [Data]? {
        var (parts, rest) = ([Data](), blob[...])
        while !rest.isEmpty {
            guard rest.count >= 4 else { return nil }
            let length = rest.prefix(4).reduce(0) { $0 << 8 | Int($1) }
            rest = rest.dropFirst(4)
            guard rest.count >= length else { return nil }
            parts.append(Data(rest.prefix(length)))
            rest = rest.dropFirst(length)
        }
        return parts
    }
}

/// The keys of a machine, one a line. A line nobody can read stays as it is.
nonisolated struct KeyRing: Hashable, Sendable {
    private(set) var lines: [String]
    /// Kept, so that adding a key and taking it away again changes nothing.
    private let end: String

    init(_ text: String) {
        lines = text.split(whereSeparator: \.isNewline).map(String.init)
        end = text.hasSuffix("\n") ? "\n" : ""
    }

    var text: String { lines.isEmpty ? "" : lines.joined(separator: "\n") + end }

    mutating func remove(at index: Int) { lines.remove(at: index) }

    /// Takes one key or several, each on its line. All of them, or none when one is wrong.
    mutating func add(_ typed: String) -> Bool {
        guard let added = Self.read(typed) else { return false }
        let known = Set(lines.compactMap { PublicKey($0)?.blob })
        lines += added.filter { line in PublicKey(line).map { !known.contains($0.blob) } ?? false }
        return true
    }

    /// `nil` when there is no key in it, or something that is not one.
    static func read(_ typed: String) -> [String]? {
        let lines = typed.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return !lines.isEmpty && lines.allSatisfy { PublicKey($0) != nil } ? lines : nil
    }
}
