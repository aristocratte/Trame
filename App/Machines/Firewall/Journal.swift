import Observation
import ProxmoxKit
import SwiftUI

/// What came to a firewall and was written down, followed for as long as somebody looks.
@Observable
final class Journal {
    private(set) var lines: Reading<[WallJournalLine]> = .pending
    @ObservationIgnored private var entries: [FirewallLogEntry] = []
    private let link: any ServerFirewallLink
    private let place: FirewallPlace

    init(of place: FirewallPlace, link: any ServerFirewallLink) { (self.place, self.link) = (place, link) }

    /// Runs until the surrounding task is cancelled.
    func follow() async {
        var end: Int?
        entries = []
        while !Task.isCancelled {
            do throws(ProxmoxError) {
                let log = try await link.firewallLog(of: place, after: end)
                entries = (entries + log.entries).suffix(1000)
                if end == nil || !log.entries.isEmpty { withAnimation(Motion.layout) { lines = .ready(WallJournalLine.gathered(entries)) } }
                end = log.end
            } catch .cancelled { return } catch {
                if lines.value == nil { lines = .failed(error.explanation) }
            }
            try? await Task.sleep(for: .seconds(3), tolerance: .seconds(1))
        }
    }
}

/// The same thing that came several times: whoever tries a door tries it a hundred times.
nonisolated struct WallJournalLine: Identifiable, Equatable {
    struct ID: Hashable {
        let chain: String
        let action: String
        let isByPolicy: Bool
        let source: String
        let transport: String
        let port: Int?
    }

    let id: ID
    let last: FirewallLogEntry
    let count: Int

    /// The latest first.
    static func gathered(_ entries: [FirewallLogEntry]) -> [WallJournalLine] {
        let groups = Dictionary(grouping: entries) { ID(chain: $0.chain, action: $0.action, isByPolicy: $0.isByPolicy, source: $0.source, transport: $0.transport, port: $0.destinationPort) }
        return groups.compactMap { id, entries in entries.last.map { WallJournalLine(id: id, last: $0, count: entries.count) } }
            .sorted { ($0.last.date, $0.last.id) > ($1.last.date, $1.last.id) }
    }
}

nonisolated extension WallJournalLine {
    /// Going in, as opposed to going out.
    var comesIn: Bool { !last.chain.hasSuffix("-OUT") }

    var verdict: Verdict { Verdict(rawValue: last.action) ?? .ignore }

    private var service: Service? { last.transport == "icmp" ? .named("Ping") : Service.named(after: last.transport, port: last.destinationPort) }

    /// « SSH depuis home-lab ». The names are those of addresses people know.
    func sentence(naming names: [String: String]) -> String {
        let subject = service?.spoken ?? ([last.transport.uppercased()] + [last.destinationPort].compactMap(\.self).map(String.init)).joined(separator: " ")
        let address = Self.plain(comesIn ? last.source : last.destination)
        return "\(subject.prefix(1).uppercased() + subject.dropFirst()) \(comesIn ? "depuis" : "vers") \(names[address] ?? address)"
    }

    /// The journal writes out all the zeros of an IPv6 address.
    private static func plain(_ address: String) -> String { (try? AddressRange(address))?.text ?? address }

    var arrival: Arrival {
        Arrival(source: try? AddressRange(last.source), destination: try? AddressRange(last.destination), transport: last.transport, port: last.destinationPort, card: card)
    }

    /// `veth109i1-IN` is the second card of 109.
    private var card: String? { last.chain.wholeMatch(of: /(?:tap|veth)\d+i(\d+)-(?:IN|OUT)/).map { "net\($0.1)" } }

    /// Which rule decided, or why none had to.
    func reason(among rules: [FirewallRule], with groups: [SecurityGroup], knowing book: AddressBook) -> String? {
        if last.isByPolicy { return "Aucune règle n’en parle" }
        switch last.chain {
        case "PVEFW-blacklist": return "Dans blacklist"
        case "PVEFW-smurflog": return "Fausse diffusion"
        case "PVEFW-logflags": return "Paquet impossible"
        default: break
        }
        guard let rule = rules.unfolded(comesIn ? .incoming : .outgoing, with: groups).decider(of: arrival, knowing: book), rule.action == last.action else { return nil }
        return "Règle «\u{00A0}\(RuleSentence(rule).text)\u{00A0}»"
    }

    /// What would let it through the next time.
    var remedy: FirewallRule {
        var rule = FirewallRule(direction: comesIn ? .incoming : .outgoing)
        if let service { rule.macro = service.name } else { (rule.transport, rule.destinationPort) = (last.transport, last.destinationPort.map(String.init)) }
        if comesIn { rule.source = Self.plain(last.source) } else { rule.destination = Self.plain(last.destination) }
        return rule
    }
}
