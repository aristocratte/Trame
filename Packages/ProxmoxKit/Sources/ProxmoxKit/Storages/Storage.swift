public struct Storage: Hashable, Sendable, Identifiable {
    /// `aris/local-lvm`, or the bare name for a storage shared by the whole cluster.
    public let id: String
    public let name: String
    public let node: Node.ID
    public let isShared: Bool
    /// `nil` when the storage is not mounted.
    public let usage: Usage?
    /// What can be put on it.
    public let accepts: Set<Volume.Kind>

    public init(id: String, name: String, node: Node.ID, isShared: Bool, usage: Usage?, accepts: Set<Volume.Kind>) {
        self.id = id
        self.name = name
        self.node = node
        self.isShared = isShared
        self.usage = usage
        self.accepts = accepts
    }
}
