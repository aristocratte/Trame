import Testing
@testable import ProxmoxKit

struct HostOfferTests {
    private static let bridges = StubServer.Reply.data(#"""
    [{"type":"bridge","iface":"vmbr10","active":1,"cidr6":"fd00::1/64"},{"type":"bridge","iface":"vmbr1","comments":"Labo réseau\n","bridge_ports":""},
     {"type":"bridge","iface":"vmbr0","cidr":"192.168.1.125/24","address":"192.168.1.125","netmask":"24","bridge_ports":"eno1"},{"type":"vnet","iface":"web"}]
    """#)

    @Test func `everything a host has to give`() async throws {
        let server = try StubServer([
            "GET /nodes/pve/network": [Self.bridges],
            "GET /nodes/pve/capabilities/qemu/cpu": [.data(#"[{"name":"x86-64-v2-AES","vendor":"default","custom":0},{"name":"host","vendor":"default","custom":0},{"name":"custom-lab","vendor":"GenuineIntel","custom":1}]"#)],
            "GET /nodes/pve/capabilities/qemu/machines": [.data(#"""
            [{"id":"pc-i440fx-9.2","type":"i440fx","version":"9.2"},{"id":"pc-i440fx-10.0","type":"i440fx","version":"10.0"},{"id":"pc-q35-9.2","type":"q35","version":"9.2"},
             {"id":"pc-q35-10.0","type":"q35","version":"10.0"},{"id":"pc-q35-9.2+pve1","type":"q35","version":"9.2+pve1"}]
            """#)],
            "GET /nodes/pve/hardware/pci": [.data(#"""
            [{"id":"0000:00:02.0","class":"0x030000","vendor":"0x8086","device":"0x9bc8","vendor_name":"Intel Corporation","device_name":"CometLake-S GT2 [UHD Graphics 630]","iommugroup":0},
             {"id":"0000:01:00.0","class":"0x010802","vendor":"0x1e4b","device":"0x1202","iommugroup":-1}]
            """#)],
            "GET /nodes/pve/hardware/usb": [.data(#"""
            [{"busnum":1,"devnum":1,"class":9,"level":0,"port":0,"speed":"480","vendid":"1d6b","prodid":"0002","manufacturer":"Linux xhci-hcd","product":"xHCI Host Controller"},
             {"busnum":1,"devnum":2,"class":0,"level":1,"port":2,"speed":"12","usbpath":"3","vendid":"046d","prodid":"c52b","manufacturer":"Logitech","product":"USB Receiver"},
             {"busnum":1,"devnum":3,"class":0,"level":1,"port":4,"speed":"12","usbpath":"5","vendid":"046d","prodid":"c52b","manufacturer":"Logitech","product":"USB Receiver"},
             {"busnum":2,"devnum":4,"class":"0","level":1,"port":1,"speed":"5000","usbpath":"2","vendid":"0bda","prodid":"9210"}]
            """#)],
            "GET /cluster/mapping/dir": [.data(#"""
            [{"id":"photos","description":"","map":["node=pve2,path=/tank/photos","node=pve,path=/mnt/photos"]},{"id":"archives","map":["path=/mnt/archives,node=pve"]},
             {"id":"elsewhere","map":["node=pve2,path=/mnt"]}]
            """#)],
        ])
        #expect(try await server.client.offer(of: "pve") == HostOffer(
            bridges: [
                .init(name: "vmbr0", address: "192.168.1.125/24", comment: nil), .init(name: "vmbr1", address: nil, comment: "Labo réseau"),
                .init(name: "vmbr10", address: "fd00::1/64", comment: nil), .init(name: "web", address: nil, comment: nil),
            ],
            processorModels: ["custom-lab", "host", "x86-64-v2-AES"],
            chipsets: ["pc-q35-10.0", "pc-i440fx-10.0", "pc-q35-9.2+pve1", "pc-q35-9.2", "pc-i440fx-9.2"],
            pciDevices: [
                .init(id: "0000:00:02.0", name: "Intel Corporation CometLake-S GT2 [UHD Graphics 630]"), .init(id: "0000:01:00.0", name: "0000:01:00.0"),
            ],
            usbDevices: [.init(id: "046d:c52b", name: "Logitech USB Receiver"), .init(id: "0bda:9210", name: "0bda:9210")],
            sharedFolders: ["archives", "photos"]
        ))
        #expect(server.requests.first?.query == "type=any_bridge")
    }

    /// Devices ask for the Sys.Modify privilege, and folders for version 8.4.
    @Test func `what is refused, or unknown to this version, is left empty`() async throws {
        let refused = StubServer.Reply.refusal(status: 403, message: "Permission check failed (/, Sys.Modify)")
        let server = try StubServer([
            "GET /nodes/pve/network": [Self.bridges], "GET /nodes/pve/capabilities/qemu/cpu": [.data(#"[{"name":"host"}]"#)],
            "GET /nodes/pve/hardware/pci": [refused], "GET /nodes/pve/hardware/usb": [refused],
            "GET /cluster/mapping/dir": [.refusal(status: 501, message: "Method 'GET /cluster/mapping/dir' not implemented")],
        ])
        let offer = try await server.client.offer(of: "pve")
        #expect(offer.bridges.count == 4)
        #expect(offer.processorModels == ["host"])
        #expect(offer.chipsets.isEmpty && offer.pciDevices.isEmpty && offer.usbDevices.isEmpty && offer.sharedFolders.isEmpty)
    }

    @Test func `a host that does not answer has nothing to offer, and says why`() async throws {
        let away = try StubServer("GET /nodes/pve2/network", .http(595, ""))
        await #expect(throws: ProxmoxError.rejected("The node does not answer (HTTP 595).")) { try await away.client.offer(of: "pve2") }

        let cut = try StubServer(["GET /nodes/pve/network": [Self.bridges], "GET /nodes/pve/capabilities/qemu/cpu": [.failure(.networkConnectionLost)]])
        let error = await #expect(throws: ProxmoxError.self) { try await cut.client.offer(of: "pve") }
        guard case .unreachable = error else {
            Issue.record("unexpected error: \(String(describing: error))")
            return
        }
    }
}
