/// Who can do what with a device inside a container: `0660`.
nonisolated struct AccessMode: Hashable, Sendable {
    /// Each is a sum: 4 to read, 2 to write, 1 to run.
    var owner: Int
    var group: Int
    var others: Int

    /// What Proxmox does when nothing is written.
    static let usual = AccessMode(owner: 6, group: 6, others: 0)

    init(owner: Int, group: Int, others: Int) {
        (self.owner, self.group, self.others) = (owner, group, others)
    }

    init?(_ text: String) {
        let digits = text.compactMap(\.wholeNumberValue)
        guard text.count == 4, text.hasPrefix("0"), digits.count == 4, digits.allSatisfy({ $0 < 8 }) else { return nil }
        self.init(owner: digits[1], group: digits[2], others: digits[3])
    }

    var text: String { "0\(owner)\(group)\(others)" }

    /// In words, for those that make sense for a device.
    static func title(of right: Int) -> String {
        switch right & 6 {
        case 0: "Aucun droit"
        case 2: "Écrire"
        case 4: "Lire"
        default: "Lire et écrire"
        }
    }
}
