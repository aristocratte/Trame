import Foundation

/// Machines and storages put together, so that something can be granted on all of them at once.
public struct ResourcePool: Hashable, Sendable, Identifiable {
    /// `lab`, or `lab/web` inside it. Three levels at most.
    public var id: String
    public var comment = ""
    /// Each is in one pool at most.
    public var machines: Set<Machine.ID> = []
    public var storages: Set<String> = []

    public init(_ id: String) { self.id = id }
}

extension ProxmoxClient {
    public func resourcePools() async throws(ProxmoxError) -> [ResourcePool] {
        var pools: [ResourcePool] = []
        for entry in try await api.call(.get, ["pools"]).elements() {
            var pool = ResourcePool(try entry["poolid"].decode())
            pool.comment = try entry["comment"].decodeIfPresent() ?? ""
            for member in try await api.call(.get, ["pools"], ["poolid": pool.id]).elements().first?["members"].elements() ?? [] {
                if let machine: Machine.ID = try member["vmid"].decodeIfPresent() { pool.machines.insert(machine) }
                // Once for each host.
                if let storage: String = try member["storage"].decodeIfPresent() { pool.storages.insert(storage) }
            }
            pools.append(pool)
        }
        return pools.sorted(using: KeyPathComparator(\.id, comparator: .localizedStandard))
    }

    public func add(_ pool: ResourcePool) async throws(ProxmoxError) {
        try await api.call(.post, ["pools"], ["poolid": pool.id, "comment": pool.comment])
        try await change(ResourcePool(pool.id), to: pool)
    }

    /// A machine that is in another pool leaves it.
    public func change(_ pool: ResourcePool, to new: ResourcePool) async throws(ProxmoxError) {
        var parameters: Parameters = ["poolid": pool.id]
        if new.comment != pool.comment { parameters["comment"] = new.comment }
        parameters["vms"] = Set(new.machines.subtracting(pool.machines).map(String.init)).listed
        if parameters["vms"] != nil { parameters["allow-move"] = "1" }
        parameters["storage"] = new.storages.subtracting(pool.storages).listed
        try await api.call(.put, ["pools"], parameters)

        var removal: Parameters = ["poolid": pool.id, "delete": "1"]
        removal["vms"] = Set(pool.machines.subtracting(new.machines).map(String.init)).listed
        removal["storage"] = pool.storages.subtracting(new.storages).listed
        if removal["vms"] != nil || removal["storage"] != nil { try await api.call(.put, ["pools"], removal) }
    }

    /// What was in it stays where it is. What had been granted on it goes.
    public func remove(_ pool: ResourcePool) async throws(ProxmoxError) {
        // Proxmox only deletes an empty one.
        if !pool.machines.isEmpty || !pool.storages.isEmpty { try await change(pool, to: ResourcePool(pool.id)) }
        try await api.call(.delete, ["pools"], ["poolid": pool.id])
    }
}
