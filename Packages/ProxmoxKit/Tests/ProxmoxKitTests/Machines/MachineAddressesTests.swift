import Testing
@testable import ProxmoxKit

struct MachineAddressesTests {
    private static let containerSetup = #"""
    [{"key":"hostname","value":"web"},{"key":"digest","value":"abc"},
     {"key":"net0","value":"name=eth0,bridge=vmbr0,hwaddr=BC:24:11:6D:21:59,ip=dhcp,type=veth"},
     {"key":"net1","value":"name=eth1,bridge=vmbr1,hwaddr=BC:24:11:6D:21:60,ip6=fd00:1:22:33:44:55:66:77/64,type=veth"}]
    """#

    @Test func `Docker bridges inside a container do not leak through`() async throws {
        let bridges = (0..<30).map {
            #"{"name":"br-\#($0)","hwaddr":"02:42:ac:11:00:\#($0 + 10)","inet":"172.\#($0 + 17).0.1/16","inet6":"fe80::42/64"}"#
        }
        let server = try StubServer([
            "GET /nodes/pve/lxc/109/pending": [.data(Self.containerSetup)],
            "GET /nodes/pve/lxc/109/interfaces": [.data(#"""
            [{"name":"lo","hwaddr":"00:00:00:00:00:00","inet":"127.0.0.1/8","inet6":"::1/128"},
             \#(bridges.joined(separator: ",")),
             {"name":"eth1","hwaddr":"bc:24:11:6D:21:60","inet6":"fd00::2/64"},
             {"name":"eth0","hwaddr":"bc:24:11:6D:21:59","inet":"192.168.1.46/24","inet6":"fe80::be24:11ff:fe6d:2159/64"}]
            """#)],
        ])
        #expect(try await server.client.addresses(of: .sample(.container)) == ["192.168.1.46", "fd00::2"])
    }

    /// `inet` and `hwaddr` are on their way out in Proxmox's source.
    @Test func `the newer form of a container's interfaces lists every address`() async throws {
        let server = try StubServer([
            "GET /nodes/pve/lxc/109/pending": [.data(Self.containerSetup)],
            "GET /nodes/pve/lxc/109/interfaces": [.data(#"""
            [{"name":"eth0","hardware-address":"bc:24:11:6D:21:59","hwaddr":"bc:24:11:6D:21:59","inet":"192.168.1.47/24","ip-addresses":[
               {"ip-address":"192.168.1.46","ip-address-type":"inet","prefix":24},
               {"ip-address":"2001:db8::46","ip-address-type":"inet6","prefix":64},
               {"ip-address":"192.168.1.47","ip-address-type":"inet","prefix":24}]},
             {"name":"docker0","hardware-address":"02:42:ac:11:00:01","ip-addresses":[{"ip-address":"172.17.0.1","ip-address-type":"inet","prefix":16}]},
             {"name":"eth1","hardware-address":"bc:24:11:6D:21:60","ip-addresses":[]}]
            """#)],
        ])
        #expect(try await server.client.addresses(of: .sample(.container)) == ["192.168.1.46", "192.168.1.47", "2001:db8::46"])
    }

    @Test func `a virtual machine is asked through its guest agent`() async throws {
        let server = try StubServer([
            "GET /nodes/pve/qemu/110/pending": [.data(#"[{"key":"net0","value":"virtio=BC:24:11:4A:7E:BB,bridge=vmbr0,firewall=1"}]"#)],
            "GET /nodes/pve/qemu/110/agent/network-get-interfaces": [.data(#"""
            {"result":[
              {"name":"lo","hardware-address":"00:00:00:00:00:00","ip-addresses":[{"ip-address":"127.0.0.1","ip-address-type":"ipv4","prefix":8}]},
              {"name":"wg0","ip-addresses":[{"ip-address":"10.9.0.1","ip-address-type":"ipv4","prefix":24}]},
              {"name":"ens18","hardware-address":"bc:24:11:4a:7e:bb","ip-addresses":[
                {"ip-address":"fe80::be24:11ff:fe4a:7ebb","ip-address-type":"ipv6","prefix":64},
                {"ip-address":"169.254.7.7","ip-address-type":"ipv4","prefix":16},
                {"ip-address":"192.168.1.50","ip-address-type":"ipv4","prefix":24}]}]}
            """#)],
        ])
        #expect(try await server.client.addresses(of: .sample(.virtualMachine, id: 110)) == ["192.168.1.50"])
    }

    @Test(arguments: [
        StubServer.Reply.refusal(status: 500, message: #"QEMU guest agent is not running\n"#),
        .refusal(status: 403, message: #"Permission check failed (/vms/110, VM.GuestAgent.Audit)\n"#),
        // What an agent without this command gives: a success for Proxmox.
        .data(#"{"result":{"error":{"class":"CommandNotFound","desc":"The command guest-network-get-interfaces has not been found"}}}"#),
    ])
    func `a machine nobody can question has no known address`(reply: StubServer.Reply) async throws {
        let server = try StubServer([
            "GET /nodes/pve/qemu/110/pending": [.data(#"[{"key":"net0","value":"e1000=BC:24:11:4A:7E:BB,bridge=vmbr0"}]"#)],
            "GET /nodes/pve/qemu/110/agent/network-get-interfaces": [reply],
        ])
        #expect(try await server.client.addresses(of: .sample(.virtualMachine, id: 110)).isEmpty)
    }

    @Test func `a stopped machine is not asked for its addresses`() async throws {
        let server = try StubServer([:])
        #expect(try await server.client.addresses(of: .sample(.container, isRunning: false)).isEmpty)
        #expect(server.requests.isEmpty)
    }

    @Test func `a container that has just stopped answers null`() async throws {
        let server = try StubServer([
            "GET /nodes/pve/lxc/109/pending": [.data(Self.containerSetup)],
            "GET /nodes/pve/lxc/109/interfaces": [.data("null")],
        ])
        #expect(try await server.client.addresses(of: .sample(.container)).isEmpty)
    }

    @Test func `losing the network while asking for addresses is still a failure`() async throws {
        let server = try StubServer([
            "GET /nodes/pve/lxc/109/pending": [.data(Self.containerSetup)],
            "GET /nodes/pve/lxc/109/interfaces": [.http(401, "")],
        ])
        await #expect(throws: ProxmoxError.signInRefused) { try await server.client.addresses(of: .sample(.container)) }
    }
}
