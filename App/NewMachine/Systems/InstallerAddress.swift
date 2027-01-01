import Foundation
import ProxmoxKit

/// Where an installer is on the web, as somebody has pasted it.
nonisolated struct InstallerAddress: Hashable, Sendable {
    let url: URL

    /// `nil` for what leads nowhere: half an address, or something else.
    init?(_ typed: String) {
        var text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.contains("://") { text = "https://\(text)" }
        guard let mark = text.firstRange(of: "://") else { return nil }
        // Proxmox only knows them in lower case.
        text.replaceSubrange(..<mark.lowerBound, with: text[..<mark.lowerBound].lowercased())
        guard let url = URL(string: text), ["http", "https"].contains(url.scheme), url.host()?.isEmpty == false, url.pathComponents.count > 1 else { return nil }
        self.url = url
    }

    static func check(_ typed: String) -> TypingCheck {
        if typed.allSatisfy(\.isWhitespace) { return .empty }
        if InstallerAddress(typed) != nil { return .valid }
        let isElsewhere = typed.contains("://") && typed.firstMatch(of: /^\s*https?:\/\//.ignoresCase()) == nil || typed.hasPrefix("magnet:")
        return isElsewhere ? .wrong("Le serveur ne télécharge que par http ou https") : .unfinished("L’adresse complète du fichier, jusqu’à .iso")
    }

    /// What the host finds there: a file it can fetch, or why it cannot, in words that help.
    func read(asking host: @Sendable (URL) async throws(ProxmoxError) -> RemoteFile) async -> Reading<RemoteFile> {
        let answer: RemoteFile
        do {
            answer = try await host(url)
        } catch .rejected(let message) where message.contains(/'(405|501)\b/) {
            // Some sites only answer to those who fetch.
            answer = RemoteFile(address: url, name: url.lastPathComponent, size: nil)
        } catch {
            return .failed(words(for: error))
        }
        if answer.isInstaller { return .ready(answer) }
        // `…/clonezilla.iso/download`
        let named = url.pathComponents.lazy.map { RemoteFile(address: url, name: $0, size: answer.size) }.last(where: \.isInstaller)
        return named.map(Reading.ready) ?? .failed(answer.name.contains(".")
            ? "\(answer.name) n’est pas un installeur\u{00A0}: il faut un fichier .iso ou .img"
            : "Cette adresse mène à une page, pas à un fichier .iso ou .img")
    }

    /// Proxmox repeats what it was told: `invalid server response: '404 Not Found'`
    private func words(for error: ProxmoxError) -> String {
        guard case .rejected(let message) = error, let status = message.firstMatch(of: /'([0-9]{3}) (.*)'/) else { return error.explanation }
        let site = url.host() ?? ""
        return switch status.1 {
        case "404", "410": "Il n’y a rien à cette adresse"
        case "401", "403": "\(site) refuse de donner ce fichier"
        case "500" where status.2.hasPrefix("Can't"): "Le serveur n’arrive pas à joindre \(site)"
        default: "\(site) répond «\u{00A0}\(status.1) \(status.2)\u{00A0}»"
        }
    }
}
