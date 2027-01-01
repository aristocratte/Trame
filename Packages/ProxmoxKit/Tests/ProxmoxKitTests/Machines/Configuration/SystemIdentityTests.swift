import Testing
@testable import ProxmoxKit

struct SystemIdentityTests {
    private static let uuid = "5f0c2d1e-7a3b-4c6d-9e8f-0a1b2c3d4e5f"

    @Test func `read plain or encoded`() {
        let expected = SystemIdentity(uuid: Self.uuid, manufacturer: "Dell", serial: "A1")
        #expect(Configuration(["smbios1": "uuid=\(Self.uuid),manufacturer=Dell,serial=A1"])[.systemIdentity] == expected)
        #expect(Configuration(["smbios1": "base64=1,manufacturer=RGVsbA==,serial=QTE=,uuid=\(Self.uuid)"])[.systemIdentity] == expected)
        #expect(Configuration()[.systemIdentity] == SystemIdentity())
    }

    @Test func `always written encoded, except the UUID`() {
        var configuration = Configuration(["smbios1": "uuid=\(Self.uuid)"])
        configuration[.systemIdentity].manufacturer = "Société, Inc."
        configuration[.systemIdentity].sku = "R 730"
        #expect(configuration["smbios1"] == "uuid=\(Self.uuid),manufacturer=U29jacOpdMOpLCBJbmMu,sku=UiA3MzA=,base64=1")
        #expect(configuration[.systemIdentity] == SystemIdentity(uuid: Self.uuid, manufacturer: "Société, Inc.", sku: "R 730"))
        // The rest was plain: it cannot stay so next to `base64=1`.
        var plain = Configuration(["smbios1": "manufacturer=Dell,uuid=\(Self.uuid),future=1"])
        plain[.systemIdentity].product = "R730"
        #expect(plain["smbios1"] == "manufacturer=RGVsbA==,uuid=\(Self.uuid),future=1,product=UjczMA==,base64=1")
    }

    @Test func `emptied, it leaves nothing`() {
        var configuration = Configuration(["smbios1": "uuid=\(Self.uuid),serial=QTE=,base64=1"])
        configuration[.systemIdentity].serial = ""
        #expect(configuration["smbios1"] == "uuid=\(Self.uuid)")
        configuration[.systemIdentity].uuid = ""
        #expect(configuration["smbios1"] == nil)
    }
}
