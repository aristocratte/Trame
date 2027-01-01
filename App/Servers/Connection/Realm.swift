import ProxmoxKit

/// Where an account is kept. Proxmox asks for it next to the name: `root@pam`.
nonisolated struct Realm: Identifiable, Hashable, Sendable {
    let id: String
    let name: String

    /// The two that every Proxmox has. They are there before the server has been asked, and its own list replaces them.
    static let usual = [Realm(id: "pam", name: "Linux PAM"), Realm(id: "pve", name: "Proxmox VE")]
}

nonisolated extension Realm {
    /// The usual two carry a whole sentence as their title.
    init(_ realm: ServerProbe.Realm) {
        self = Self.usual.first { $0.id == realm.id } ?? Realm(id: realm.id, name: realm.title)
    }
}

nonisolated extension UserID {
    /// `root` in the realm that is chosen, or `root@pam` the way Proxmox writes it. The name of a directory account can hold an `@` of its own.
    init?(typed: String, in realm: Realm.ID, among realms: [Realm]) {
        var (name, realm) = (Substring(typed.trimmingCharacters(in: .whitespaces)), realm)
        if let at = name.lastIndex(of: "@"), let written = realms.first(where: { $0.id == name[name.index(after: at)...] }) {
            (name, realm) = (name[..<at], written.id)
        }
        guard !name.isEmpty, !name.contains(where: { $0.isWhitespace || ":/".contains($0) }), "\(name)@\(realm)".count <= 64 else { return nil }
        self.init(name: String(name), realm: realm)
    }
}
