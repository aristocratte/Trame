import Dispatch
import Foundation
import ProxmoxKit
import Security

/// The login keychain of the Mac, the one kept in a file.
///
/// The other one, which iOS has too, wants an access group, and only a provisioning profile can give one: the app has none.
/// Here macOS remembers which app wrote an item, by its signature. It lets that app read it again, and asks the person about any other.
actor LoginKeychain: SecretVault {
    /// macOS may ask for a password, and keeps the caller waiting for the answer: never on a thread the rest of the app needs.
    private let queue = DispatchSerialQueue(label: "com.aris.trame.keychain")
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    func secret(of server: SavedServer.ID) throws(VaultRefusal) -> String? {
        var question = Self.item(of: server)
        question[kSecReturnData] = true
        question[kSecMatchLimit] = kSecMatchLimitOne
        var found: CFTypeRef?
        guard try Self.isDone(SecItemCopyMatching(question as CFDictionary, &found)) else { return nil }
        return (found as? Data).map { String(decoding: $0, as: UTF8.self) }
    }

    func keep(_ token: APIToken, of server: SavedServer.ID) throws(VaultRefusal) {
        // The label is what Keychain Access shows.
        let values: [CFString: Any] = [kSecValueData: Data(token.secret.utf8), kSecAttrLabel: "Trame, \(token.id)"]
        if try Self.isDone(SecItemUpdate(Self.item(of: server) as CFDictionary, values as CFDictionary)) { return }
        let item = Self.item(of: server).merging(values) { _, new in new }
        _ = try Self.isDone(SecItemAdd(item as CFDictionary, nil))
    }

    func erase(_ server: SavedServer.ID) throws(VaultRefusal) {
        _ = try Self.isDone(SecItemDelete(Self.item(of: server) as CFDictionary))
    }

    private static func item(of server: SavedServer.ID) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: "com.aris.trame", kSecAttrAccount: server]
    }

    /// `false` when there is no such item.
    private static func isDone(_ status: OSStatus) throws(VaultRefusal) -> Bool {
        switch status {
        case errSecSuccess: return true
        case errSecItemNotFound: return false
        case errSecInteractionNotAllowed, errSecInteractionRequired: throw .locked
        case errSecUserCanceled, errSecAuthFailed: throw .denied
        default: throw .failed(SecCopyErrorMessageString(status, nil) as String? ?? String(status))
        }
    }
}
