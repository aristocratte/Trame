import ProxmoxKit

/// The systems on their way to the storages of a server. It fetches each of them once, however many machines wait for it.
final class SystemFetches {
    /// Asked for from here: they can be ended once nobody waits for them any more.
    private var ours: Set<TaskID> = []
    private var latest: Task<Void, Never>?

    /// The task that brings a system: one that is under way, wherever it was asked for, or a new one. `nil` when the system is there.
    func task(bringing download: SystemDownload, to storage: Storage, in session: ServerSession) async throws(ProxmoxError) -> TaskID? {
        // One at a time: the next one finds what this one has started.
        let before = latest
        let request = Task { () -> Result<TaskID?, ProxmoxError> in
            await before?.value
            do throws(ProxmoxError) { return .success(try await find(download, to: storage, in: session)) } catch { return .failure(error) }
        }
        latest = Task { _ = await request.value }
        return try await request.value.get()
    }

    private func find(_ download: SystemDownload, to storage: Storage, in session: ServerSession) async throws(ProxmoxError) -> TaskID? {
        let volume = download.volume(on: storage)
        // Proxmox would not write over it.
        if try await session.link.volumes(on: storage).contains(where: { $0.id == volume }) { return nil }
        if let record = session.tasks.first(where: { $0.isRunning && $0.brings(volume, to: storage) }) { return record.id }
        let task = try await session.link.fetch(download, to: storage)
        ours.insert(task)
        await session.refresh()
        return task
    }

    /// Ends a download that nobody waits for any more, unless it was asked for elsewhere.
    func release(_ task: TaskID, over link: any ServerLink) async {
        if ours.remove(task) != nil { try? await link.interrupt(task) }
    }
}

nonisolated extension TaskRecord {
    /// Proxmox only says the name of the file, not which storage it goes to.
    fileprivate func brings(_ volume: Volume.ID, to storage: Storage) -> Bool {
        kind == "download" && id.node == storage.node && subject.map { volume.hasSuffix("/\($0)") } == true
    }
}
