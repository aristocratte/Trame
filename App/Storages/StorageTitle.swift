import ProxmoxKit

nonisolated extension ClusterSnapshot {
    /// Each host of a cluster has its own `local`: « local sur bis ».
    func title(of storage: Storage) -> String { nodes.count > 1 && !storage.isShared ? "\(storage.name) sur \(storage.node)" : storage.name }
}
