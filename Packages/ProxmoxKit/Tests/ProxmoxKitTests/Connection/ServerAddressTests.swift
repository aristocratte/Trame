import Testing
@testable import ProxmoxKit

struct ServerAddressTests {
    @Test(arguments: [
        ("192.168.1.10", "192.168.1.10", 8006),
        ("  pve.lan\n", "pve.lan", 8006),
        ("PVE.Lan", "pve.lan", 8006),
        ("pve", "pve", 8006),
        ("pve_1.lan:8007", "pve_1.lan", 8007),
        ("pve.lan:8006", "pve.lan", 8006),
        ("https://pve.lan:8006/#v1:0:18:4:::::::", "pve.lan", 8006),
        ("HTTPS://pve.lan", "pve.lan", 8006),
        ("http://192.168.1.10:8006", "192.168.1.10", 8006),
        ("pve.lan/api2/json?next=http://other.lan", "pve.lan", 8006),
        ("pve.example.com:443", "pve.example.com", 443),
        ("pve.lan:1", "pve.lan", 1),
        ("pve.lan:65535", "pve.lan", 65_535),
        ("fd00::1", "fd00::1", 8006),
        ("[fd00::1]", "fd00::1", 8006),
        ("[FD00:0:0::1]:8007", "fd00::1", 8007),
        ("https://[fd00::1]:8006/#v1", "fd00::1", 8006),
        ("fe80::1%lo0", "fe80::1%lo0", 8006),
    ])
    func `understands what people paste`(input: String, host: String, port: Int) throws {
        let address = try ServerAddress(parsing: input)
        #expect(address.host == host)
        #expect(address.port == port)
    }

    @Test(arguments: ["", "   ", "\n", "https://", "https:///nodes"])
    func `refuses nothing at all`(input: String) {
        #expect(throws: ServerAddress.ParsingError.empty) { try ServerAddress(parsing: input) }
    }

    @Test(arguments: [
        "pve lan", "pve.lan 8006", "pve.lan:0", "pve.lan:65536", "pve.lan:99999999999999999999", "pve.lan:-1", "pve.lan:abc",
        "pve.lan:", "pve..lan", ".lan", "root@pve.lan", "pve%20lan", "[pve.lan]", "[fd00::1", "fd00::1]:8006", "[fd00::g]", "[]",
        // The system would complete these into other addresses.
        "192.168.1", "192.168.1.300", "8006",
    ])
    func `refuses what cannot be an address`(input: String) {
        #expect(throws: ServerAddress.ParsingError.unusable) { try ServerAddress(parsing: input) }
    }

    @Test(arguments: [
        ("https://pve.lan:8006/", "pve.lan"),
        ("pve.lan:8007", "pve.lan:8007"),
        ("fd00::1", "fd00::1"),
        ("[fd00::1]:8007", "[fd00::1]:8007"),
    ])
    func `shows the port only when it is unusual, and reads its own text back`(input: String, displayName: String) throws {
        let address = try ServerAddress(parsing: input)
        #expect(address.displayName == displayName)
        #expect(try ServerAddress(parsing: address.displayName) == address)
    }

    @Test(arguments: [
        ("pve.lan", "https://pve.lan:8006/api2/extjs"),
        ("[fd00::1]:8007", "https://[fd00::1]:8007/api2/extjs"),
        ("fe80::1%lo0", "https://[fe80::1%25lo0]:8006/api2/extjs"),
    ])
    func `always becomes an HTTPS address`(input: String, url: String) throws {
        #expect(try ServerAddress(parsing: input).apiRoot.absoluteString == url)
    }
}
