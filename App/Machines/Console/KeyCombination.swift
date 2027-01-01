import RemoteScreenKit

/// Keys that a Mac does not have, or keeps for itself.
nonisolated struct KeyCombination: Hashable, Identifiable {
    let title: String
    let keys: [RemoteKey]

    var id: String { title }

    /// Opens the session of Windows, restarts an old Linux.
    static let controlAltDelete = KeyCombination(title: "Ctrl Alt Suppr", keys: [.control, .alt, .delete])
    /// The rest, by family.
    static let others = [
        [KeyCombination(title: "Échap", keys: [escape]), KeyCombination(title: "Tab", keys: [tab]), KeyCombination(title: "Windows", keys: [windows])],
        // From one text console of Linux to the next.
        (1...6).map { KeyCombination(title: "Ctrl Alt F\($0)", keys: [.control, .alt, .function($0)]) },
    ]

    private static let escape = RemoteKey(keysym: 0xFF1B)
    private static let tab = RemoteKey(keysym: 0xFF09)
    private static let windows = RemoteKey(keysym: 0xFFEB)
}
