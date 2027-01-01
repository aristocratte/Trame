/// The motherboard a virtual machine believes it has: a family, and the version of it when it is held to one.
nonisolated struct Chipset: Hashable, Sendable {
    enum Family: String, CaseIterable, Sendable {
        case i440fx, q35
    }

    var family: Family
    /// `9.0`, `9.2+pve1`. `nil`: always the latest.
    var version: String?

    init(_ family: Family, version: String? = nil) {
        self.family = family
        self.version = version
    }

    /// Empty, `pc`, `q35`, `pc-i440fx-9.0`, `pc-q35-9.0`. `nil` for anything else.
    init?(_ text: String) {
        switch text {
        case "", "pc": self.init(.i440fx)
        case "q35": self.init(.q35)
        default:
            guard let match = text.wholeMatch(of: /pc-(i440fx|q35)-(.+)/), let family = Family(rawValue: String(match.1)) else { return nil }
            self.init(family, version: String(match.2))
        }
    }

    /// As Proxmox writes it. The latest i440fx is what it does when nothing is written.
    var text: String {
        if let version { return "pc-\(family.rawValue)-\(version)" }
        return family == .q35 ? "q35" : ""
    }

    /// The versions of a family among what a host offers, in the order it gives them.
    static func versions(of family: Family, in offer: [String]) -> [String] {
        offer.compactMap { Chipset($0) }.filter { $0.family == family }.compactMap(\.version)
    }
}
