import Foundation

/// A system the server fetches itself, for a machine to be made of it.
public enum SystemDownload: Hashable, Sendable {
    /// From the catalogue of Proxmox.
    case template(ContainerTemplate.ID)
    case installer(RemoteFile)

    /// What it will be called once it is there: `local:vztmpl/debian-13-standard_13.6-1_amd64.tar.zst`
    ///
    /// An installer of that name must not be there already: Proxmox writes over nothing.
    public func volume(on storage: Storage) -> Volume.ID {
        switch self {
        case .template(let file): "\(storage.name):vztmpl/\(file)"
        case .installer(let file): "\(storage.name):iso/\(file.name)"
        }
    }
}

/// A system ready to be unpacked in a container, as the catalogue of Proxmox lists it.
public struct ContainerTemplate: Hashable, Sendable, Identifiable {
    /// The name of its file: `debian-13-standard_13.6-1_amd64.tar.zst`
    public let id: String
    /// `debian-13-standard`
    public let package: String
    /// `13.6-1`. The name of the file may say another.
    public let version: String
    /// `debian-13`, or `alpine` alone.
    public let system: String
    /// `system`, `mail`, `turnkeylinux`
    public let section: String
    /// `Debian 13 Trixie (standard)`
    public let headline: String
    public let details: String

    public init(id: String, package: String, version: String, system: String, section: String, headline: String, details: String) {
        self.id = id
        self.package = package
        self.version = version
        self.system = system
        self.section = section
        self.headline = headline
        self.details = details
    }
}

/// An installer on the web, as the server sees it from where it is.
public struct RemoteFile: Hashable, Sendable {
    public let address: URL
    /// What it will be called on the server: `debian-13.6.0-amd64-netinst.iso`. One that is compressed, `….iso.bz2`, is not any more once it is there.
    public let name: String
    /// What there is to fetch. `nil` when the other end does not say.
    public let size: Int64?
    /// `bz2`
    let compression: String?

    /// - Parameter name: as it is over there.
    public init(address: URL, name: String, size: Int64?) {
        let packed = name.wholeMatch(of: /(.+)\.(gz|bz2|zst|lzo)/.ignoresCase())
        self.address = address
        self.name = Self.stored(packed.map { String($0.1) } ?? name)
        self.size = size
        compression = packed?.2.lowercased()
    }

    /// Proxmox fetches nothing else as an installer.
    public var isInstaller: Bool { name.wholeMatch(of: /.+\.(iso|img)/.ignoresCase()) != nil }

    /// How Proxmox names a file: without folders, and with nothing but plain characters.
    static func stored(_ name: String) -> String {
        name.replacing(/.*[\/\\]/, with: "").replacing(/[^A-Za-z0-9_.\-]/.matchingSemantics(.unicodeScalar), with: "_")
    }
}

extension ProxmoxClient {
    /// The catalogue as the server fetched it last night, sorted by name.
    public func containerTemplates(for node: Node.ID) async throws(ProxmoxError) -> [ContainerTemplate] {
        var templates: [ContainerTemplate] = []
        for entry in try await api.call(.get, ["nodes", node, "aplinfo"]).elements() {
            templates.append(ContainerTemplate(
                id: try entry["template"].decode(), package: try entry["package"].decode(), version: try entry["version"].decodeIfPresent() ?? "",
                system: try entry["os"].decodeIfPresent() ?? "", section: try entry["section"].decodeIfPresent() ?? "",
                headline: try entry["headline"].decodeIfPresent() ?? "", details: try entry["description"].decodeIfPresent() ?? ""
            ))
        }
        // Proxmox gives another order each time.
        return templates.sorted(using: KeyPathComparator(\.id, comparator: .localizedStandard))
    }

    /// Asks the other end about a file, without fetching it.
    public func remoteFile(at address: URL, seenFrom node: Node.ID) async throws(ProxmoxError) -> RemoteFile {
        let answer = try await api.call(.get, ["nodes", node, "query-url-metadata"], ["url": address.absoluteString])
        // Without a name, it is a page, or an address that ends with a slash.
        let name = try answer["filename"].decodeIfPresent() ?? address.lastPathComponent
        return RemoteFile(address: address, name: name, size: try answer["size"].decodeIfPresent())
    }

    /// Returns once the server has started to fetch it.
    public func fetch(_ download: SystemDownload, to storage: Storage) async throws(ProxmoxError) -> TaskID {
        let node = ["nodes", storage.node]
        let answer: Payload
        switch download {
        case .template(let file):
            answer = try await api.call(.post, node + ["aplinfo"], ["storage": storage.name, "template": file])
        case .installer(let file):
            var parameters: Parameters = ["content": "iso", "filename": file.name, "url": file.address.absoluteString]
            parameters["compression"] = file.compression
            answer = try await api.call(.post, node + ["storage", storage.name, "download-url"], parameters)
        }
        return try TaskID(parsing: answer.decode())
    }
}
