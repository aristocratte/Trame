import Foundation

/// What somebody is asked for after his password.
public struct SecondFactor: Hashable, Sendable, Identifiable {
    /// `totp:3f2a…`, `recovery`
    public let id: String
    public let kind: Kind
    public var comment: String
    public let createdAt: Date?
    public var isOn: Bool

    public enum Kind: String, Hashable, Sendable {
        /// The codes of an application, that change every thirty seconds.
        case codes = "totp"
        /// A key, a fingerprint: what a browser asks for.
        case passkey = "webauthn"
        case u2f, yubico
        /// Codes to keep on paper, each good for once.
        case recovery
    }

    public init(id: String, kind: Kind, comment: String = "", createdAt: Date? = nil, isOn: Bool = true) {
        (self.id, self.kind, self.comment, self.createdAt, self.isOn) = (id, kind, comment, createdAt, isOn)
    }
}

/// An account that has second factors.
public struct GuardedAccount: Hashable, Sendable, Identifiable {
    public let id: UserID
    public var factors: [SecondFactor]
    /// After too many wrong codes: those of an application are refused until somebody unlocks them.
    public var areCodesLocked: Bool
    /// After even more: every second factor is refused until then.
    public var lockedUntil: Date?

    public init(_ id: UserID, factors: [SecondFactor], areCodesLocked: Bool = false, lockedUntil: Date? = nil) {
        (self.id, self.factors, self.areCodesLocked, self.lockedUntil) = (id, factors, areCodesLocked, lockedUntil)
    }

    public func isLocked(now: Date = .now) -> Bool { areCodesLocked || lockedUntil.map { $0 > now } ?? false }
}

/// What an application and Proxmox share, for the same codes to come out of both. It is shown while it is set up, and kept nowhere.
public struct CodeSeed: Hashable, Sendable, Concealed {
    /// `JBSWY3DPEHPK3PXP…`, to type when a picture cannot be read.
    public let secret: String

    public init() {
        let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")
        var chance = SystemRandomNumberGenerator()
        // 160 bits, five to a letter: what the standard asks for.
        secret = String((0..<32).map { _ in letters.randomElement(using: &chance)! })
    }

    /// What the picture says to the application: `otpauth://totp/aris:root@pam?secret=…`
    public func link(for user: UserID, on server: String) -> String {
        "otpauth://totp/\(server.percentEncoded):\("\(user)".percentEncoded)?secret=\(secret)&issuer=\(server.percentEncoded)&algorithm=SHA1&digits=6&period=30"
    }

    public var description: String { "a seed" }
}

extension ProxmoxClient {
    /// Only those who have some.
    public func guardedAccounts() async throws(ProxmoxError) -> [GuardedAccount] {
        var accounts: [GuardedAccount] = []
        for entry in try await api.call(.get, ["access", "tfa"]).elements() {
            var account = GuardedAccount(try entry["userid"].decode(), factors: [])
            for factor in try entry["entries"].elements() {
                // One this version does not know cannot be spoken of.
                guard let kind = SecondFactor.Kind(rawValue: try factor["type"].decode()) else { continue }
                account.factors.append(SecondFactor(
                    id: try factor["id"].decode(), kind: kind, comment: try factor["description"].decodeIfPresent() ?? "",
                    createdAt: try factor["created"].decodeIfPresent(), isOn: try factor["enable"].decodeIfPresent() ?? true
                ))
            }
            account.areCodesLocked = try entry["totp-locked"].decodeIfPresent() ?? false
            account.lockedUntil = try entry["tfa-locked-until"].decodeIfPresent()
            if !account.factors.isEmpty { accounts.append(account) }
        }
        return accounts.sorted(using: KeyPathComparator(\.id.description, comparator: .localizedStandard))
    }

    /// The only one of these that Proxmox takes from a token.
    public func unlockFactors(of user: UserID) async throws(ProxmoxError) {
        try await api.call(.put, ["access", "users", "\(user)", "unlock-tfa"])
    }

    /// He then enters with his password alone, when it was his last one.
    public func remove(_ factor: SecondFactor, of user: UserID) async throws(ProxmoxError) {
        try await callAsRoot(.delete, ["access", "tfa", "\(user)", factor.id])
    }

    public func turn(_ factor: SecondFactor, on isOn: Bool, of user: UserID) async throws(ProxmoxError) {
        try await callAsRoot(.put, ["access", "tfa", "\(user)", factor.id], ["enable": isOn ? "1" : "0"])
    }

    /// - Parameter code: what the application shows now. It proves that both have the same seed.
    public func add(_ seed: CodeSeed, to user: UserID, on server: String, named name: String, code: String) async throws(ProxmoxError) {
        try await callAsRoot(.post, ["access", "tfa", "\(user)"], [
            "type": "totp", "description": name, "totp": seed.link(for: user, on: server), "value": code.filter { !$0.isWhitespace },
        ])
    }

    /// Ten codes, told this once. Proxmox refuses while there are some already.
    public func makeRecoveryCodes(for user: UserID) async throws(ProxmoxError) -> [String] {
        try await callAsRoot(.post, ["access", "tfa", "\(user)"], ["type": "recovery"])["recovery"].elements().map { code throws(ProxmoxError) in try code.decode() }
    }
}
