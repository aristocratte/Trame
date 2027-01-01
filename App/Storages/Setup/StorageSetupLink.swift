import ProxmoxKit

/// Where the server keeps things.
nonisolated protocol StorageSetupLink: Sendable {
    func storageDefinitions() async throws(ProxmoxError) -> [StorageDefinition]
    func add(_ storage: StorageDefinition, password: String?) async throws(ProxmoxError)
    func change(_ storage: StorageDefinition, to new: StorageDefinition, password: String?) async throws(ProxmoxError)
    func removeStorage(_ id: StorageDefinition.ID) async throws(ProxmoxError)
    /// What a host finds that a storage of this kind could be.
    func candidates(for kind: String, _ query: [String: String], seenFrom node: Node.ID) async throws(ProxmoxError) -> [String]
    /// Sends a file of this Mac. Returns once it is there, with the task that puts it in its place.
    func send(_ file: LocalFile, to storage: Storage, progress: @escaping @Sendable (Double) -> Void) async throws(ProxmoxError) -> TaskID
    func pruning(of storage: Storage, keeping retention: Retention) async throws(ProxmoxError) -> [PruningVerdict]
    func prune(_ storage: Storage, keeping retention: Retention) async throws(ProxmoxError) -> TaskID
}

nonisolated extension ProxmoxClient: StorageSetupLink {}
