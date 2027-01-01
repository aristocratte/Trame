import Foundation
import Testing
@testable import ProxmoxKit

struct UsageHistoryTests {
    @Test func `gaps are skipped and points put in order`() async throws {
        let server = try StubServer("GET /nodes/pve/lxc/109/rrddata", .data(#"""
        [{"time":1798388100,"cpu":0.5,"mem":8955846250.6,"maxmem":10737418240,"netin":2664.75,"netout":354.05,"diskread":68.25,"diskwrite":614290.5},
         {"time":1798388040,"maxmem":10737418240},
         {"time":1798387980,"cpu":"0.0206","mem":"1024","maxmem":2048},
         {"time":1798388160,"cpu":0.1,"maxmem":10737418240,"netin":1,"netout":1},
         {"time":1798388220,"cpu":null,"mem":1,"maxmem":2}]
        """#))
        #expect(try await server.client.history(of: .sample(.container), over: .day) == [
            UsageSample(date: Date(timeIntervalSince1970: 1_798_387_980), processor: 0.0206, memory: Usage(used: 1024, total: 2048), received: 0, sent: 0, read: 0, written: 0),
            UsageSample(
                date: Date(timeIntervalSince1970: 1_798_388_100), processor: 0.5,
                memory: Usage(used: 8_955_846_251, total: 10_737_418_240), received: 2664.75, sent: 354.05, read: 68.25, written: 614_290.5
            ),
        ])
        #expect(server.requests.first?.query == "timeframe=day&cf=AVERAGE")
    }

    @Test func `a node names its memory differently`() async throws {
        let server = try StubServer("GET /nodes/pve/rrddata", .data(
            #"[{"time":1798387980,"cpu":0.02,"memused":3,"memtotal":4,"mem":1,"maxmem":2,"netin":5,"netout":6}]"#
        ))
        #expect(try await server.client.history(of: "pve", over: .hour).map(\.memory) == [Usage(used: 3, total: 4)])
        #expect(server.requests.first?.query == "timeframe=hour&cf=AVERAGE")
    }

    @Test func `a machine that was never on has no history`() async throws {
        let server = try StubServer("GET /nodes/pve/lxc/109/rrddata", .data(#"[{"time":1798387980},{"time":1798388040}]"#))
        #expect(try await server.client.history(of: .sample(.container), over: .year).isEmpty)
    }
}
