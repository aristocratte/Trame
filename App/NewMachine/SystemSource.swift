import ProxmoxKit

/// What a new machine starts from: a template for a container, an installer for a virtual machine.
nonisolated enum SystemSource: Hashable, Sendable {
    /// On a storage already.
    case stored(Volume.ID)
    /// The server has to fetch it first.
    case download(SystemDownload, to: Storage)

    /// Where it is, or will be: `local:iso/debian-13.6.0-amd64-netinst.iso`
    var volume: Volume.ID {
        switch self {
        case .stored(let volume): volume
        case .download(let download, let storage): download.volume(on: storage)
        }
    }
}
