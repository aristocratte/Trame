import Foundation
import Testing
@testable import ProxmoxKit

struct SystemDownloadTests {
    private static let task = "UPID:pve:0029A489:0F29D5D6:6B308956:download:debian-13.6.0-amd64-netinst.iso:root@pam!trame:"
    private static let storage = Storage(id: "pve/local", name: "local", node: "pve", isShared: false, usage: nil, accepts: [.installer, .containerTemplate])

    private func address(_ text: String) throws -> URL { try #require(URL(string: text)) }

    /// The file of the last one has another version than the one it is listed with.
    @Test func `the catalogue, always in the same order`() async throws {
        let server = try StubServer("GET /nodes/pve/aplinfo", .data(#"""
        [{"template":"ubuntu-25.04-standard_25.04-1.1_amd64.tar.zst","package":"ubuntu-25.04-standard","version":"25.04-1","os":"ubuntu-25.04","section":"system",
          "headline":"Ubuntu 25.04 Plucky (standard)","description":"A small Ubuntu 25.04 Plucky Puffin system including all standard packages.","type":"lxc"},
         {"template":"alpine-3.22-default_20250617_amd64.tar.xz","package":"alpine-3.22-default","version":"20250617","os":"alpine","section":"system",
          "headline":"LXC default image for alpine 3.22 (20250617)","description":"","infopage":"https://linuxcontainers.org","architecture":"amd64"}]
        """#))
        #expect(try await server.client.containerTemplates(for: "pve") == [
            ContainerTemplate(
                id: "alpine-3.22-default_20250617_amd64.tar.xz", package: "alpine-3.22-default", version: "20250617", system: "alpine", section: "system",
                headline: "LXC default image for alpine 3.22 (20250617)", details: ""
            ),
            ContainerTemplate(
                id: "ubuntu-25.04-standard_25.04-1.1_amd64.tar.zst", package: "ubuntu-25.04-standard", version: "25.04-1", system: "ubuntu-25.04", section: "system",
                headline: "Ubuntu 25.04 Plucky (standard)", details: "A small Ubuntu 25.04 Plucky Puffin system including all standard packages."
            ),
        ])
    }

    @Test func `the server looks at an address before it fetches it`() async throws {
        let server = try StubServer(["GET /nodes/pve/query-url-metadata": [
            .data(#"{"filename":"debian-13.6.0-amd64-netinst.iso","size":790626304,"mimetype":"application/x-iso9660-image"}"#), .data(#"{"mimetype":"text/html"}"#),
        ]])
        let debian = try address("https://cdimage.debian.org/debian-13.6.0-amd64-netinst.iso?a=1&b=c%2Bd")
        #expect(try await server.client.remoteFile(at: debian, seenFrom: "pve") == RemoteFile(address: debian, name: "debian-13.6.0-amd64-netinst.iso", size: 790_626_304))
        #expect(server.requests.first?.query == "url=https%3A%2F%2Fcdimage.debian.org%2Fdebian-13.6.0-amd64-netinst.iso%3Fa%3D1%26b%3Dc%252Bd")

        // A page, not a file: it has no name of its own.
        let page = try await server.client.remoteFile(at: address("https://www.debian.org/distrib/"), seenFrom: "pve")
        #expect((page.name, page.size, page.isInstaller) == ("distrib", nil, false))
    }

    @Test func `an address that leads nowhere`() async throws {
        let server = try StubServer("GET /nodes/pve/query-url-metadata", .refusal(status: 500, message: #"invalid server response: '404 Not Found'\n"#))
        let address = try address("https://example.org/a.iso")
        await #expect(throws: ProxmoxError.rejected("invalid server response: '404 Not Found'")) { try await server.client.remoteFile(at: address, seenFrom: "pve") }
    }

    @Test(arguments: [
        ("debian-13.6.0-amd64-netinst.iso", "debian-13.6.0-amd64-netinst.iso", nil, true),
        ("Win11 25H2 (Français).iso", "Win11_25H2__Fran_ais_.iso", nil, true),
        ("e\u{301}te\u{301}.img", "e_te_.img", nil, true),
        (#"C:\images/dvd/a+b%20c.ISO"#, "a_b_20c.ISO", nil, true),
        ("OPNsense-26.1-dvd-amd64.iso.bz2", "OPNsense-26.1-dvd-amd64.iso", "bz2", true),
        ("openwrt.img.GZ", "openwrt.img", "gz", true),
        ("haos_ova-16.3.qcow2.xz", "haos_ova-16.3.qcow2.xz", nil, false), ("virtio-win.iso.zip", "virtio-win.iso.zip", nil, false), (".iso", ".iso", nil, false), ("", "", nil, false),
    ] as [(String, String, String?, Bool)])
    func `a file is called what Proxmox will call it`(name: String, stored: String, compression: String?, isInstaller: Bool) throws {
        let file = RemoteFile(address: try address("https://example.org/file"), name: name, size: nil)
        #expect((file.name, file.compression, file.isInstaller) == (stored, compression, isInstaller))
        #expect(SystemDownload.installer(file).volume(on: Self.storage) == "local:iso/\(stored)")
    }

    @Test func `an installer is fetched, and decompressed on the way`() async throws {
        let line = "POST /nodes/pve/storage/local/download-url"
        let server = try StubServer(line, .data(#""\#(Self.task)""#))
        for name in ["a.iso", "a.iso.bz2"] {
            let file = RemoteFile(address: try address("https://example.org/\(name)?key=x%2By&b"), name: name, size: nil)
            #expect(try await server.client.fetch(.installer(file), to: Self.storage).rawValue == Self.task)
        }
        #expect(server.requests.map(\.line) == [line, line])
        #expect(server.requests.map(\.body) == [
            "content=iso&filename=a.iso&url=https%3A%2F%2Fexample.org%2Fa.iso%3Fkey%3Dx%252By%26b",
            "content=iso&filename=a.iso&url=https%3A%2F%2Fexample.org%2Fa.iso.bz2%3Fkey%3Dx%252By%26b&compression=bz2",
        ])
    }

    @Test func `a template is fetched by its name, and stays with the others`() async throws {
        let server = try StubServer("POST /nodes/pve/aplinfo", .data(#""\#(Self.task)""#))
        let download = SystemDownload.template("debian-13-standard_13.6-1_amd64.tar.zst")
        #expect(try await server.client.fetch(download, to: Self.storage).rawValue == Self.task)
        #expect(server.requests.map(\.body) == ["storage=local&template=debian-13-standard_13.6-1_amd64.tar.zst"])
        #expect(download.volume(on: Self.storage) == "local:vztmpl/debian-13-standard_13.6-1_amd64.tar.zst")
    }
}
