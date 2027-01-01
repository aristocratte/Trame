import Testing
@testable import ProxmoxKit

struct PackageSourceTests {
    private static let answer = #"""
        {"digest":"abc","errors":[{"path":"/etc/apt/sources.list.d/ceph.list.before-20260914","error":"invalid extension"},{"path":"/etc/apt/sources.list.d/broken.list","error":"line 1: malformed"}],
         "files":[{"path":"/etc/apt/sources.list","file-type":"list","digest":[1],"repositories":[{"Types":["deb"],"URIs":["http://deb.debian.org/debian"],"Suites":["stable"],"Components":["main"],"Enabled":1,"FileType":"list"},{"Types":["deb"],"URIs":["https://pkgs.tailscale.com/stable/debian"],"Suites":["./"],"Enabled":0,"FileType":"list"}]},
                  {"path":"/etc/apt/sources.list.d/pve-enterprise.list","file-type":"list","digest":[2],"repositories":[{"Types":["deb"],"URIs":["https://enterprise.proxmox.com/debian/pve"],"Suites":["bookworm"],"Components":["pve-enterprise"],"Enabled":1,"FileType":"list"}]}],
         "infos":[{"index":"0","kind":"origin","message":"Debian","path":"/etc/apt/sources.list"},{"index":"1","kind":"origin","message":"Other","path":"/etc/apt/sources.list"},{"index":"0","kind":"warning","property":"Suites","message":"use the name of the stable distribution instead of 'stable'!","path":"/etc/apt/sources.list"}],
         "standard-repos":[{"handle":"enterprise","name":"Enterprise","status":1},{"handle":"no-subscription","name":"No-Subscription","status":null},{"handle":"ceph-squid-enterprise","name":"Ceph","status":0}]}
        """#

    @Test func `what Proxmox says apart is said of the right source`() async throws {
        let sources = try await StubServer("GET /nodes/pve/apt/repositories", .data(Self.answer)).client.packageSources(of: "pve")
        #expect(sources.sources.map(\.origin) == ["Debian", nil, nil])
        #expect(sources.sources.map(\.isOn) == [true, false, true])
        #expect(sources.sources.map(\.remarks.count) == [1, 0, 0])
        #expect(sources.sources.map(\.needsSubscription) == [false, false, true])
        #expect(sources.offers.map(\.isOn) == [true, nil, false] && sources.bringsProxmox)
        #expect(sources.offers.map(\.free.handle) == ["no-subscription", "no-subscription", "ceph-squid-no-subscription"])
        #expect(sources.unreadable.map(\.reason) == ["line 1: malformed"])
        #expect(sources.skipped == ["/etc/apt/sources.list.d/ceph.list.before-20260914"])
    }

    @Test func `a change goes with what was read`() async throws {
        let server = try StubServer([
            "GET /nodes/pve/apt/repositories": [.data(Self.answer)], "POST /nodes/pve/apt/repositories": [.data("null")], "PUT /nodes/pve/apt/repositories": [.data("null")],
        ])
        let known = try await server.client.packageSources(of: "pve")
        try await server.client.turn(known.sources[1], on: true, of: "pve", among: known)
        try await server.client.add(known.offers[0].free, to: "pve")
        #expect(server.requests.dropFirst().map(\.body) == ["path=%2Fetc%2Fapt%2Fsources.list&index=1&enabled=1&digest=abc", "handle=no-subscription"])
    }
}
