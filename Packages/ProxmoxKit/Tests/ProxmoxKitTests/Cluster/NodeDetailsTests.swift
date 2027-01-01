import Testing
@testable import ProxmoxKit

struct NodeDetailsTests {
    private func details(_ status: String) async throws -> NodeDetails {
        try await StubServer("GET /nodes/pve/status", .data(status)).client.details(of: "pve")
    }

    private static let load = #""loadavg":["0.12","0.17","0.19"],"swap":{"used":441974784,"total":8589930496,"free":8147955712}"#

    @Test func `versions, processor and load`() async throws {
        #expect(try await details(#"""
        {"pveversion":"pve-manager/8.4.21/2606ac850d46da29","current-kernel":{"sysname":"Linux","release":"6.8.12-4-pve"},\#(Self.load),
         "kversion":"Linux 6.8.12-4-pve #1 SMP","cpuinfo":{"model":"Intel(R) Core(TM) i5-10500T CPU @ 2.30GHz","cpus":24,"cores":6,"sockets":2}}
        """#) == NodeDetails(
            proxmoxVersion: "8.4.21", kernel: "6.8.12-4-pve",
            processor: NodeDetails.Processor(model: "Intel(R) Core(TM) i5-10500T CPU @ 2.30GHz", cores: 12, threads: 24),
            loadAverage: [0.12, 0.17, 0.19], swap: Usage(used: 441_974_784, total: 8_589_930_496)
        ))
    }

    @Test func `an older host only gives its kernel in a sentence`() async throws {
        let details = try await details(
            #"{"pveversion":"pve-manager/7.4-17/513c62be","kversion":"Linux 5.15.131-2-pve #1 SMP PVE 5.15.131-3","cpuinfo":{"model":"AMD","cpus":4},\#(Self.load)}"#
        )
        #expect(details.proxmoxVersion == "7.4-17")
        #expect(details.kernel == "5.15.131-2-pve")
    }

    @Test func `a version that cannot be read is reported`() async throws {
        await #expect(throws: ProxmoxError.unexpectedResponse(#"/nodes/pve/status.pveversion: no version in "nine""#)) {
            try await details(#"{"pveversion":"nine","kversion":"Linux 6 #1","cpuinfo":{"model":"AMD"}}"#)
        }
    }
}
