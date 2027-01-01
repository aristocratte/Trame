import Foundation
import Observation
import ProxmoxKit

/// The files of this Mac on their way to the storages of a server. They go on whatever page is on show.
@Observable
final class Uploads {
    @Observable
    final class Upload: Identifiable {
        let name: String
        let storage: Storage.ID
        let size: Int64
        /// From 0 to 1.
        fileprivate(set) var progress = 0.0
        /// Why it did not get there.
        fileprivate(set) var failure: String?
        @ObservationIgnored fileprivate var work: Task<Void, Never>?

        fileprivate init(_ file: LocalFile, to storage: Storage) { (name, size, self.storage) = (file.name, file.size, storage.id) }
    }

    private(set) var all: [Upload] = []

    /// - Parameter url: chosen by the person, which is what lets a sandboxed app read it.
    func send(_ url: URL, to storage: Storage, in session: ServerSession) {
        let isOpen = url.startAccessingSecurityScopedResource()
        guard let file = LocalFile(url) else { return }
        let upload = Upload(file, to: storage)
        all.append(upload)
        upload.work = Task {
            defer { if isOpen { url.stopAccessingSecurityScopedResource() } }
            do throws(ProxmoxError) {
                let task = try await session.link.parts.storages.send(file, to: storage) { progress in Task { @MainActor in upload.progress = max(upload.progress, progress) } }
                try await session.end(of: task)
                forget(upload)
            } catch .cancelled { forget(upload) } catch { upload.failure = error.explanation }
            await session.refresh()
        }
    }

    func stop(_ upload: Upload) {
        upload.work?.cancel()
        forget(upload)
    }

    private func forget(_ upload: Upload) { all.removeAll { $0 === upload } }
}
