/// How a virtual machine sees its processors: so many sockets of so many cores, and how many of them are there when it starts.
nonisolated struct Topology: Equatable, Sendable {
    private(set) var sockets: Int
    /// Of each socket.
    private(set) var cores: Int
    /// `nil`: all of them.
    private(set) var plugged: Int?

    var total: Int { sockets * cores }

    init(sockets: Int, cores: Int, plugged: Int? = nil) {
        (self.sockets, self.cores, self.plugged) = (max(1, sockets), max(1, cores), plugged)
    }

    /// Between as many sockets as before, which takes a multiple of them.
    mutating func give(_ total: Int) {
        cores = max(1, Int((Double(total) / Double(sockets)).rounded(.up)))
        // Proxmox does not start a machine that plugs in more than it has.
        plugged = plugged.map { min($0, self.total) }
    }

    /// The same total between other sockets.
    mutating func split(between sockets: Int) {
        guard splits.contains(sockets) else { return }
        (self.sockets, cores) = (sockets, total / sockets)
    }

    /// The numbers of sockets that can share the total evenly. Proxmox stops at 128.
    var splits: [Int] { (1...min(total, 128)).filter { total.isMultiple(of: $0) } }
}
