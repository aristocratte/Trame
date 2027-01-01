import Foundation

/// The file the list of servers is written in. It holds no secret.
nonisolated struct ServerShelf: Sendable {
    let file: URL

    /// In the folder macOS keeps for the app, out of reach of the others.
    static let standard = ServerShelf(file: .applicationSupportDirectory.appending(path: "Trame/servers.json"))

    /// One that cannot be read does not take the others with it.
    func read() -> [SavedServer] {
        guard let data = try? Data(contentsOf: file), let entries = try? JSONDecoder().decode([Entry].self, from: data) else { return [] }
        return entries.compactMap(\.server)
    }

    func write(_ servers: [SavedServer]) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(servers).write(to: file, options: .atomic)
    }

    private struct Entry: Decodable {
        let server: SavedServer?
        init(from decoder: any Decoder) { server = try? SavedServer(from: decoder) }
    }
}
