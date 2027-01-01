import ProxmoxKit
import Testing
@testable import Trame

struct CrowdTests {
    @Test func `each command goes to the machines it makes sense for`() async throws {
        let session = ServerSession(name: "aris", link: RecordedLink(pace: 0))
        await session.refresh()
        let machines = try #require(session.snapshot).machines
        let crowd = MachineCrowd(machines: machines, busy: [110])
        #expect(crowd.targets(of: .start).map(\.id) == [108])
        #expect(crowd.targets(of: .shutdown).map(\.id) == [100, 109])
        #expect(crowd.backUpTargets.map(\.id) == [100, 108, 109])
        #expect(crowd.targets(of: .shutdown).sentence == "accueil-web et labo-intranet-dev")
    }
}
