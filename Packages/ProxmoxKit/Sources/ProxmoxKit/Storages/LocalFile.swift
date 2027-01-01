import Foundation

/// A file of this computer, to be put on a storage.
public struct LocalFile: Hashable, Sendable {
    public let url: URL
    /// What it will be called on the server.
    public let name: String
    public let size: Int64

    /// `nil` when it cannot be read.
    public init?(_ url: URL) {
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize else { return nil }
        // An accent goes, and leaves its letter.
        (self.url, name, self.size) = (url, RemoteFile.stored(url.lastPathComponent.folding(options: .diacriticInsensitive, locale: nil)), Int64(size))
    }

    /// What Proxmox takes it for, by its name. `nil` for what it would refuse.
    public var kind: Volume.Kind? {
        if name.wholeMatch(of: /.+\.(iso|img)/.ignoresCase()) != nil { return .installer }
        if name.wholeMatch(of: /.+\.tar\.(gz|xz|zst)/.ignoresCase()) != nil { return .containerTemplate }
        if name.wholeMatch(of: /.+\.(ova|qcow2|raw|vmdk)/.ignoresCase()) != nil { return .other("import") }
        return nil
    }
}

extension ProxmoxClient {
    /// Returns once everything is sent, with the task that puts it in its place. Proxmox writes over a file of the same name.
    ///
    /// - Parameter progress: from 0 to 1, from any thread.
    public func send(_ file: LocalFile, to storage: Storage, progress: @escaping @Sendable (Double) -> Void) async throws(ProxmoxError) -> TaskID {
        let content = switch file.kind {
        case .installer: "iso"
        case .containerTemplate: "vztmpl"
        case .other(let name): name
        default: throw .rejected("wrong file extension")
        }
        let answer = try await api.send(FileDispatch(file, with: ["content": content], progress: progress), to: ["nodes", storage.node, "storage", storage.name, "upload"])
        return try TaskID(parsing: answer.decode())
    }
}
