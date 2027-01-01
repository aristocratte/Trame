import Testing
@testable import ProxmoxKit

struct ResourcePoolTests {
    private static func pool(_ machines: Set<Int>, _ storages: Set<String> = []) -> ResourcePool {
        var pool = ResourcePool("lab/web")
        (pool.machines, pool.storages) = (machines, storages)
        return pool
    }

    @Test func `a pool says what is in it`() async throws {
        let server = try StubServer("GET /pools", .data(#"[{"poolid":"lab/web","members":[{"id":"qemu/110","vmid":110,"type":"qemu"},{"id":"storage/pve/local","storage":"local","type":"storage"},{"id":"storage/pve2/local","storage":"local","type":"storage"}]}]"#))
        #expect(try await server.client.resourcePools() == [Self.pool([110], ["local"])])
        #expect(server.requests.map(\.query) == [nil, "poolid=lab%2Fweb"])
    }

    @Test func `only what differs goes in or out`() async throws {
        let server = try StubServer("PUT /pools", .data("null"))
        try await server.client.change(Self.pool([109, 110], ["local"]), to: Self.pool([110, 111]))
        #expect(server.requests.map(\.body) == ["poolid=lab%2Fweb&vms=111&allow-move=1", "poolid=lab%2Fweb&delete=1&vms=109&storage=local"])
    }

    @Test func `it is emptied before it is deleted`() async throws {
        let server = try StubServer(["PUT /pools": [.data("null")], "DELETE /pools": [.data("null")]])
        try await server.client.remove(Self.pool([110]))
        #expect(server.requests.last?.query == "poolid=lab%2Fweb")
        #expect(server.requests.contains { $0.body == "poolid=lab%2Fweb&delete=1&vms=110" })
    }
}
