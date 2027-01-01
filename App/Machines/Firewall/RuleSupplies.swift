import Observation
import ProxmoxKit

/// What rules can be made of, whatever they protect: the ready-made services, and the groups of the server.
@Observable
final class RuleSupplies {
    private(set) var services = Service.usual
    private(set) var groups: Reading<[SecurityGroup]> = .pending
    private let link: any ServerFirewallLink

    init(link: any ServerFirewallLink) { self.link = link }

    func load() async {
        async let services: Void = loadServices()
        await loadGroups()
        await services
    }

    func loadGroups() async {
        do throws(ProxmoxError) { groups = .ready(try await link.securityGroups()) } catch .cancelled { return } catch { groups = .failed(error.explanation) }
    }

    /// They come with Proxmox, and do not change.
    private func loadServices() async {
        guard services == Service.usual, let macros = try? await link.firewallMacros(), !macros.isEmpty else { return }
        services = Service.offered(by: macros)
    }
}

/// What a rule can be made of, where it is written.
struct RuleContext {
    var services: [Service]
    /// `nil` in a group, which holds no other.
    var groups: [SecurityGroup]?
    var book: AddressBook
    /// The cards of a machine, the interfaces of a host.
    var cards: [Choice<String>] = []
    /// `192.168.1.0/24`
    var localNetwork: String?
    /// Whether a rule can be about what a host hands on from one network to another.
    var canForward = false
}

nonisolated extension SecurityGroup {
    /// What it lets in, in a few words.
    var summary: String {
        let passage = Passage(.incoming, of: Firewall(rules: rules))
        if !passage.accepted.isEmpty { return passage.summary(naming: 4) }
        return rules.isEmpty ? "Vide" : rules.count == 1 ? "Une règle" : "\(rules.count) règles"
    }
}
