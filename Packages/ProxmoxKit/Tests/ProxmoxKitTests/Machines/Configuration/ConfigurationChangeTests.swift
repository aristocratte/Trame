import Testing
@testable import ProxmoxKit

struct ConfigurationChangeTests {
    private func change(from old: [String: String], _ edit: (inout Configuration) -> Void) -> ConfigurationChange {
        let old = Configuration(old)
        var new = old
        edit(&new)
        return ConfigurationChange(from: old, to: new)
    }

    @Test func `only what differs is sent`() {
        let change = change(from: ["cores": "2", "onboot": "1", "lab-option": "7", "net0": "name=eth0,bridge=vmbr0"]) {
            $0[.cores] = 4
            $0[.startsAtBoot] = false
            $0["mp0"] = "nas:8,mp=/srv"
        }
        #expect(change.values == ["cores": "4", "mp0": "nas:8,mp=/srv"])
        #expect(change.removals == ["onboot"])
        #expect(change.options == ["cores", "mp0", "onboot"])
    }

    @Test func `the same values in another order are no change`() {
        let old = ["net0": "name=eth0,bridge=vmbr0,firewall=1,ip=dhcp", "features": "nesting=1,keyctl=1", "description": "a=1,b=2"]
        #expect(change(from: old) { $0["net0"] = "name=eth0,bridge=vmbr0,ip=dhcp,firewall=1" }.isEmpty)
        #expect(change(from: old) { $0["features"] = "keyctl=1,nesting=1" }.isEmpty)
        // Words are not values.
        #expect(change(from: old) { $0["description"] = "b=2,a=1" }.options == ["description"])
    }

    /// Proxmox refuses `import-from=`, which is what is left while somebody chooses.
    @Test func `a value left empty is not sent`() {
        #expect(change(from: [:]) { $0["scsi1"] = "local-lvm:32,import-from=,ssd=1" }.values == ["scsi1": "local-lvm:32,ssd=1"])
    }

    /// A snapshot taken, or a machine locked, between the moment it was read and now.
    @Test func `what Proxmox writes itself is not ours to change`() {
        let own = [
            "digest": "b31c", "lock": "backup", "meta": "creation-qemu=9.0.2", "parent": "avant-maj", "snaptime": "1793071807", "template": "1",
            "unprivileged": "1", "runningmachine": "pc-q35-9.2+pve1",
        ]
        #expect(ConfigurationChange(from: Configuration(own), to: Configuration()).isEmpty)
        #expect(ConfigurationChange(from: Configuration(), to: Configuration(own)).isEmpty)
        #expect(change(from: [:]) { $0["unused0"] = "local-lvm:vm-110-disk-2" }.isEmpty)
        // The memory of a hibernated machine can be thrown away, not made up.
        #expect(change(from: ["vmstate": "local-lvm:vm-110-state"]) { $0["vmstate"] = nil }.removals == ["vmstate"])
        #expect(change(from: [:]) { $0["vmstate"] = "local-lvm:vm-110-state" }.isEmpty)
    }

    /// Proxmox would write the size down and leave the disk as it is.
    @Test func `the size of a disk does not change here`() {
        let old = ["scsi0": "local-lvm:vm-110-disk-1,discard=on,size=80G,ssd=1", "rootfs": "local-lvm:vm-109-disk-0,size=32G"]
        #expect(change(from: old) { $0["scsi0"] = "local-lvm:vm-110-disk-1,discard=on,size=120G,ssd=1" }.isEmpty)
        #expect(change(from: old) { $0["rootfs"] = "local-lvm:vm-109-disk-0" }.isEmpty)
        #expect(change(from: old) { $0["scsi0"] = "local-lvm:vm-110-disk-1,cache=writeback,size=1T" }.values
            == ["scsi0": "local-lvm:vm-110-disk-1,cache=writeback,size=80G"])
        // Another volume comes with its own.
        #expect(change(from: old) { $0["scsi0"] = "nas:vm-110-disk-9,size=8G" }.values == ["scsi0": "nas:vm-110-disk-9,size=8G"])
    }

    @Test func `unplugging a disk is not destroying it`() {
        let change = change(from: ["scsi1": "local-lvm:vm-110-disk-2,size=8G"]) { $0["scsi1"] = nil }
        #expect(change.removals == ["scsi1"])
        #expect(change.values.isEmpty)
    }

    /// Proxmox handles what goes first: it would destroy the volume, then fail to find it.
    @Test func `an unused disk plugged in again is not destroyed`() {
        let old = ["unused0": "local-lvm:vm-110-disk-2", "unused1": "local-lvm:vm-110-disk-3"]
        let change = change(from: old) {
            $0["scsi1"] = "local-lvm:vm-110-disk-2,ssd=1"
            $0["unused0"] = nil
        }
        #expect(change.values == ["scsi1": "local-lvm:vm-110-disk-2,ssd=1"])
        #expect(change.removals.isEmpty)
        #expect(self.change(from: old) { $0["unused1"] = nil }.removals == ["unused1"])
    }

    @Test func `the order of start does not name a device that is gone`() {
        let old = ["boot": "order=scsi0;scsi1;net0", "scsi0": "local-lvm:vm-110-disk-1", "scsi1": "local-lvm:vm-110-disk-2", "net0": "virtio"]
        let change = change(from: old) {
            $0[.bootDevices] = ["scsi1", "net0", "scsi0"]
            $0["scsi1"] = nil
        }
        #expect(change.values == ["boot": "order=net0;scsi0"])
        #expect(change.removals == ["scsi1"])
        // Proxmox sees to it when only the disk goes.
        #expect(self.change(from: old) { $0["scsi1"] = nil }.options == ["scsi1"])
    }

    @Test func `a gateway only goes with a fixed address`() {
        let card = "name=eth0,bridge=vmbr0,gw=192.168.1.1,hwaddr=BC:24:11:6D:65:81,ip=192.168.1.74/24,type=veth"
        let automatic = change(from: ["net0": card]) { $0[.address(of: "net0", in: .container)] = "dhcp" }
        #expect(automatic.values == ["net0": "name=eth0,bridge=vmbr0,hwaddr=BC:24:11:6D:65:81,ip=dhcp,type=veth"])
        let none = change(from: ["ipconfig0": "gw=192.168.1.1,ip=192.168.1.50/24"]) { $0[.address(of: "net0", in: .virtualMachine)] = "" }
        #expect(none.removals == ["ipconfig0"])
        // It is still there for somebody who changes their mind before sending.
        var draft = Configuration(["net0": card])
        draft[.address(of: "net0", in: .container)] = "dhcp"
        draft[.address(of: "net0", in: .container)] = "192.168.1.74/24"
        #expect(draft == Configuration(["net0": card]))
        let both = change(from: ["ipconfig0": "ip=dhcp"]) {
            $0[.address6(of: "net0", in: .virtualMachine)] = "2001:db8::5/64"
            $0[.gateway6(of: "net0", in: .virtualMachine)] = "2001:db8::1"
        }
        #expect(both.values == ["ipconfig0": "ip=dhcp,ip6=2001:db8::5/64,gw6=2001:db8::1"])
    }
}
