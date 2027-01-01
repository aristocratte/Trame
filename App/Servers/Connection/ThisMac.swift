import CryptoKit
import Foundation
import ProxmoxKit
import SystemConfiguration

/// This Mac, as servers know it. Each one has a token of its own, so that signing in from another cuts nobody off.
nonisolated struct ThisMac: Hashable, Sendable {
    /// `MacBook Pro de Aris`
    let name: String
    /// Four characters that are its own: two Macs often have the same name.
    let mark: String

    /// `trame-macbook-pro-de-aris-7c1e`. Always the same for this Mac: signing in again replaces its token instead of leaving another one behind.
    ///
    /// Proxmox wants letters, digits, dots and dashes. It also checks who opens a console against the whole of `user@realm!name`, in 64 characters at most.
    func tokenName(for user: UserID) -> String {
        let latin = name.applyingTransform(StringTransform("Any-Latin; Latin-ASCII; Lower"), reverse: false) ?? ""
        let words = latin.split { !$0.isASCII || !($0.isLetter || $0.isNumber) }.joined(separator: "-")
        let room = max(0, 64 - "\(user)!trame--\(mark)".count)
        return ["trame", String(words.prefix(room)).trimmingCharacters(in: ["-"]), mark].filter { !$0.isEmpty }.joined(separator: "-")
    }

    /// Next to the token, in the list Proxmox shows.
    var comment: String { "Trame sur \(name)" }
}

nonisolated extension ThisMac {
    static let current = ThisMac(name: SCDynamicStoreCopyComputerName(nil, nil) as String? ?? "Mac", mark: ownMark())

    /// From the hardware and the account of the Mac: found again after a new installation, and it tells nobody which Mac this is.
    private static func ownMark() -> String {
        var hardware = [UInt8](repeating: 0, count: 16)
        var patience = timespec(tv_sec: 1, tv_nsec: 0)
        gethostuuid(&hardware, &patience)
        return SHA256.hash(data: hardware + Array(String(getuid()).utf8)).prefix(2).map { String(format: "%02x", $0) }.joined()
    }
}
