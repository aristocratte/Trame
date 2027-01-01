import Foundation
import ProxmoxKit

/// How a server is called in the app. Two of them never have the same name.
nonisolated enum ServerName {
    /// The name of its host. A cluster has several: the one in the certificate is the one that answers.
    static func suggested(by snapshot: ClusterSnapshot?, certificate: String?, address: ServerAddress, besides taken: [String]) -> String {
        let alone = snapshot.flatMap { $0.nodes.count == 1 ? $0.nodes.first?.id : nil }
        let host = alone ?? firstWord(of: certificate) ?? firstWord(of: address.host) ?? address.host
        // One more than there are names taken: one of them is free.
        let names = [host] + (2...taken.count + 2).map { "\(host) \($0)" }
        return names.first { !isTaken($0, by: taken) } ?? host
    }

    /// Why it cannot be this one.
    static func flaw(in name: String, besides taken: [String]) -> String? {
        isTaken(name, by: taken) ? "Un autre serveur porte déjà ce nom" : nil
    }

    private static func isTaken(_ name: String, by others: [String]) -> Bool {
        others.contains { $0.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
    }

    /// `pve` in `pve.maison.lan`. An address made of numbers has none.
    private static func firstWord(of host: String?) -> String? {
        guard let word = host?.split(separator: ".").first, word.contains(where: \.isLetter), !word.contains(":"), word != "*" else { return nil }
        return String(word)
    }
}
