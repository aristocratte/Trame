import Foundation
import ProxmoxKit

nonisolated extension ServerCopy {
    /// The server fetches a file itself. Whatever stands in the way is only found out once it has begun.
    func fetch(_ download: SystemDownload, to storage: String) throws(ProxmoxError) -> Work {
        let file = try FetchedFile(download, for: storage)
        try storages.check(storage, accepts: file.kind)
        return storages[file.id] == nil ? file.work(leaving: storages.freeSpace(on: storage)) : file.workWhenPresent
    }
}

/// A file on its way from the web to a storage.
private nonisolated struct FetchedFile {
    let id: Volume.ID
    let kind: Volume.Kind
    private let address: String
    private let answer: InstallerShelf.Answer

    init(_ download: SystemDownload, for storage: String) throws(ProxmoxError) {
        switch download {
        case .template(let name):
            guard let entry = TemplateCatalog.entries.first(where: { $0.template.id == name }) else { throw .invalid("template", "no such template") }
            (id, kind, address, answer) = ("\(storage):vztmpl/\(name)", .containerTemplate, entry.address, .file(entry.size))
        case .installer(let file):
            if !file.isInstaller { throw .invalid("filename", "wrong file extension") }
            (id, kind, address, answer) = ("\(storage):iso/\(file.name)", .installer, file.address.absoluteString, InstallerShelf.answer(at: file.address))
        }
    }

    private var path: String { VolumeCopy.path(of: id) }
    private var firstLine: String { "downloading \(address) to \(path)" }
    private func work(_ log: [String], lasting seconds: Double = 1, failingWith prefix: String = "") -> Work {
        Work(kind: "download", subject: String(path.split(separator: "/").last ?? ""), seconds: seconds, log: [firstLine] + log, failurePrefix: prefix)
    }

    /// One of that name is there. Of a template, Proxmox can tell that it is the right one.
    var workWhenPresent: Work {
        if kind == .containerTemplate { return work(["calculating checksum of existing file...OK, got correct file already, no need to download"]) }
        var work = work([])
        work.finish = { [path] _ throws(ProxmoxError) in throw .rejected("refusing to override existing file '\(path)'") }
        return work
    }

    /// - Parameter room: what is left on the storage.
    func work(leaving room: Int64) -> Work {
        let size = if case .file(let size) = answer { size } else { Int64(0) }
        // From five to eight: long enough to see it go, longer for what is larger.
        let wget = WgetLog(address: address, path: "\(path).tmp_dwnl.234567", seconds: 5 + min(3, Double(size) / 1_000_000_000))
        let (lines, failure) = wget.lines(for: answer, leaving: room)
        // A template has to be as the catalogue says, an installer may come compressed.
        let isPacked = kind == .installer && ["bz2", "gz", "lzo", "zst"].contains { address.hasSuffix(".\($0)") }
        let check = kind == .containerTemplate ? ["calculating checksum...OK, checksum verified"] : []
        let opening = isPacked ? ["decompressing \(wget.path) to \(path).tmp_dcom.234567"] : []
        let end = check + opening + ["download of '\(address)' to '\(path)' finished"]

        var work = work(lines + (failure == nil ? end : []), lasting: failure == nil ? wget.seconds : 1, failingWith: "download failed: ")
        let stored = isPacked ? size * 4 : size
        work.finish = { [id, kind] server throws(ProxmoxError) in
            if let failure { throw .rejected(failure) }
            server.storages[id] = VolumeCopy(id: id, kind: kind, size: stored, content: stored, createdAt: .now, machine: nil)
        }
        return work
    }
}
