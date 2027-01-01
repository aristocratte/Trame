import Testing
@testable import ProxmoxKit

struct BootOrderTests {
    private static let hardware = [
        "scsi0": "local-lvm:vm-110-disk-1", "scsi1": "local-lvm:vm-110-disk-2", "ide0": "local:iso/debian.iso,media=cdrom",
        "ide2": "local-lvm:vm-110-cloudinit,media=cdrom", "net0": "virtio", "net1": "virtio",
    ]

    private func configuration(_ options: [String: String]) -> Configuration { Configuration(Self.hardware.merging(options) { $1 }) }

    @Test func `in the order written`() {
        #expect(configuration(["boot": "order=net0;scsi0"])[.bootDevices] == ["net0", "scsi0"])
        // How Proxmox answers for a machine that starts from nothing.
        #expect(configuration(["boot": " "])[.bootDevices] == [])
    }

    /// `c` is the disk named in `bootdisk`, `d` the CD-ROM drives, `n` the network cards, and `cdn` what is done when nothing is written.
    @Test func `the letters of old versions`() {
        #expect(configuration(["boot": "nc", "bootdisk": "scsi1"])[.bootDevices] == ["net0", "net1", "scsi1"])
        #expect(configuration(["boot": "legacy=dc", "bootdisk": "scsi7"])[.bootDevices] == ["ide0"])
        #expect(configuration(["bootdisk": "scsi0"])[.bootDevices] == ["scsi0", "ide0", "net0", "net1"])
        #expect(configuration([:])[.bootDevices] == ["ide0", "net0", "net1"])
    }

    @Test func `an old order gives way to a new one, and starting from nothing is said`() {
        var old = configuration(["boot": "cdn", "bootdisk": "scsi0"])
        old[.bootDevices] = ["scsi0"]
        #expect(old["boot"] == "order=scsi0")
        old[.bootDevices] = []
        #expect(old["boot"] == "")
        #expect(old[.bootDevices] == [])
        old[.bootDevices] = ["scsi0", "ide0", "net0", "net1"]
        #expect(old["boot"] == "cdn")
    }
}
