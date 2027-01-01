// What cloud-init tells the system inside a virtual machine when it starts. The addresses are with the network cards.

extension Setting where Value == String {
    /// Empty: the one of the image.
    public static var cloudInitUser: Setting { Setting("ciuser", fallback: "", spelled: .text) }
    /// Proxmox answers with stars instead of the password. Typing after them starts a new one, and they are never sent.
    public static var cloudInitPassword: Setting { Setting("cipassword", fallback: "", spelled: .password) }
    /// One per line.
    public static var cloudInitKeys: Setting { Setting("sshkeys", fallback: "", spelled: .percentEncoded) }
    /// `nocloud`, `configdrive2`, `opennebula`. Empty: depends on the system.
    public static var cloudInitFormat: Setting { Setting("citype", fallback: "", spelled: .text) }
    /// Files that replace what Proxmox would write: `user=local:snippets/user.yaml`. Also `network`, `meta` and `vendor`.
    public static var cloudInitFiles: Setting { Setting("cicustom", fallback: "", spelled: .text) }
}

extension Spelling where Value == String {
    fileprivate static let password = Spelling(
        // Proxmox adds a space to the stars of a password that waits for a restart.
        read: { $0.isHiddenPassword ? .hiddenPassword : $0 },
        write: { typed in
            if typed == .hiddenPassword { return typed }
            let password = typed.hasPrefix(.hiddenPassword) ? String(typed.dropFirst(String.hiddenPassword.count)) : typed
            // Fewer stars than Proxmox shows: they are being erased.
            return password.allSatisfy { $0 == "*" } ? nil : password
        }
    )
}

extension String {
    fileprivate static let hiddenPassword = "**********"

    /// The stars that stand for a password Proxmox does not tell.
    var isHiddenPassword: Bool { hasPrefix(Self.hiddenPassword) && allSatisfy { $0 == "*" || $0 == " " } }
}
