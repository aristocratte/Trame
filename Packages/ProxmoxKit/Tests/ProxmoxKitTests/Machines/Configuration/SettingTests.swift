import Testing
@testable import ProxmoxKit

/// How values are read from the text of an option, and written back into it.
struct SettingTests {
    /// The text of an option once a setting has been changed in it.
    private func text<Value>(_ setting: Setting<Value>, set to: Value, in before: String?) -> String? {
        var configuration = Configuration(before.map { [setting.option: $0] } ?? [:])
        configuration[setting] = to
        return configuration[setting.option]
    }

    @Test func `the usual value is removed rather than written`() {
        #expect(text(.startsAtBoot, set: true, in: nil) == "1")
        #expect(text(.startsAtBoot, set: false, in: "1") == nil)
        #expect(text(.hasTablet, set: false, in: nil) == "0")
        #expect(text(.hasTablet, set: true, in: "0") == nil)
        #expect(text(.cores, set: nil, in: "4") == nil)
        #expect(text(.firmware, set: "seabios", in: "ovmf") == nil)
        #expect(text(.nameserver, set: "", in: "1.1.1.1") == nil)
        #expect(text(.hasFirewall("net0"), set: false, in: "name=eth0,firewall=1") == "name=eth0")
        #expect(text(.isBackedUp("scsi0"), set: true, in: "local-lvm:vm-110-disk-1,backup=0") == "local-lvm:vm-110-disk-1")
        #expect(text(.isBackedUp("mp0"), set: true, in: "nas:vm-109-disk-1,mp=/srv") == "nas:vm-109-disk-1,mp=/srv,backup=1")
    }

    /// `sockets: 1` says nothing new, and yet it is written on the server. Moving a control and putting it back is no change.
    @Test func `a value put back as it was found leaves nothing to send`() {
        func change<Value>(_ setting: Setting<Value>, in text: String, through other: Value) -> ConfigurationChange {
            let old = Configuration([setting.option: text])
            var new = old
            let value = new[setting]
            new[setting] = other
            #expect(new != old)
            new[setting] = value
            return ConfigurationChange(from: old, to: new)
        }
        #expect(change(.sockets, in: "1", through: 2).isEmpty)
        #expect(change(.startsAtBoot, in: "0", through: true).isEmpty)
        #expect(change(.usesKVM, in: "yes", through: false).isEmpty)
        #expect(change(.memory, in: "current=512", through: 1 << 30).isEmpty)
        #expect(change(.hasFirewall("net0"), in: "name=eth0,bridge=vmbr0,firewall=1,hwaddr=BC:24:11:6D:21:59,ip=dhcp", through: false).isEmpty)
        #expect(change(.allowsNesting, in: "nesting=1,keyctl=1", through: false).isEmpty)
        #expect(change(.trimsClonedDisks, in: "1,fstrim_cloned_disks=0", through: true).isEmpty)
        #expect(change(.usesGuestAgent, in: "enabled=1,fstrim_cloned_disks=1", through: false).isEmpty)
        #expect(change(.display, in: "type=qxl,memory=32", through: "std").isEmpty)
        #expect(change(.hotplug, in: "disk,network,usb", through: []).isEmpty)
        #expect(change(.cloudInitPassword, in: "**********", through: "secret").isEmpty)
        #expect(change(.notes, in: "Site public\n", through: "").isEmpty)
        #expect(change(.bootDevices, in: "order=scsi0;net0", through: ["net0"]).isEmpty)
        #expect(change(.systemIdentity, in: "uuid=5f0c2d1e-7a3b-4c6d-9e8f-0a1b2c3d4e5f,serial=A1", through: SystemIdentity()).isEmpty)
        #expect(change(.cardModel(of: "net0"), in: "virtio=BC:24:11:4A:7E:BB,bridge=vmbr0", through: "e1000").isEmpty)
    }

    @Test(arguments: ["1": true, "on": true, "Yes": true, "true": true, "0": false, "off": false, "NO": false, "maybe": false])
    func `a flag is read the way Proxmox reads it`(text: String, isOn: Bool) {
        #expect(Configuration(["onboot": text])[.startsAtBoot] == isOn)
    }

    @Test func `memory is counted in bytes here and in MiB there`() {
        #expect(Configuration(["memory": "10240"])[.memory] == 10_737_418_240)
        #expect(Configuration(["memory": "current=10240"])[.memory] == 10_737_418_240)
        // Proxmox does not let a machine forget its memory, even when it is the usual amount.
        var shrunk = Configuration(["memory": "4096"])
        shrunk[.memory] = 512 << 20
        #expect(shrunk["memory"] == "512")
        #expect(Configuration()[.memory] == 536_870_912)
        #expect(text(.memory, set: 6_442_450_944, in: "4096") == "6144")
        #expect(text(.memory, set: 6_442_450_944, in: "current=4096") == "current=6144")
        #expect(text(.swap, set: 0, in: nil) == "0")
        #expect(text(.minimumMemory, set: 0, in: nil) == "0")
        #expect(text(.minimumMemory, set: nil, in: "0") == nil)
    }

    /// Proxmox answers "unable to delete required option 'memory'" for a container.
    @Test func `the usual amount of memory is written down all the same`() {
        #expect(text(.memory, set: 536_870_912, in: "4096") == "512")
    }

    @Test func `no limit is spelled zero or nothing`() {
        #expect(Configuration(["cpulimit": "0"])[.processorLimit] == nil)
        #expect(Configuration(["cpulimit": "1.5"])[.processorLimit] == 1.5)
        #expect(text(.processorLimit, set: 0, in: "2") == nil)
        #expect(text(.processorLimit, set: 0.1 + 0.2, in: nil) == "0.3")
        #expect(text(.processorLimit, set: 2, in: nil) == "2")
        #expect(text(.processorLimit, set: .infinity, in: nil) == nil)
        #expect(text(.limit(.reads, of: "scsi0"), set: 12.5, in: "local-lvm:vm-110-disk-1") == "local-lvm:vm-110-disk-1,mbps_rd=12.5")
        #expect(text(.limit(.readOperations, of: "scsi0"), set: 99.6, in: "local-lvm:vm-110-disk-1") == "local-lvm:vm-110-disk-1,iops_rd=100")
    }

    /// `enabled` is the one thing Proxmox always wants in this option.
    @Test func `the guest agent is said to be off when something else is said about it`() {
        #expect(text(.usesGuestAgent, set: true, in: nil) == "1")
        #expect(text(.usesGuestAgent, set: false, in: "1") == nil)
        #expect(text(.trimsClonedDisks, set: true, in: nil) == "0,fstrim_cloned_disks=1")
        #expect(text(.trimsClonedDisks, set: false, in: "0,fstrim_cloned_disks=1") == nil)
        #expect(text(.usesGuestAgent, set: false, in: "enabled=1,type=isa") == "enabled=0,type=isa")
        #expect(text(.usesGuestAgent, set: false, in: "1,type=isa") == "0,type=isa")
        #expect(text(.guestAgentChannel, set: "isa", in: "1") == "1,type=isa")
    }

    @Test(arguments: ["1,freeze-fs-on-backup=0", "1,guest-fsfreeze=0", "1,freeze-fs=0"])
    func `the freezing of file systems has had three names`(text: String) {
        #expect(!Configuration(["agent": text])[.freezesForBackup])
        #expect(self.text(.freezesForBackup, set: true, in: text) == "1")
        #expect(self.text(.freezesForBackup, set: false, in: "1") == "1,freeze-fs-on-backup=0")
    }

    @Test func `a processor keeps its model when it has flags`() {
        let configuration = Configuration(["cpu": "host,flags=+aes;-pcid"])
        #expect(configuration[.processorModel] == "host")
        #expect(configuration[.processorFlags] == ["+aes", "-pcid"])
        #expect(Configuration(["cpu": "cputype=host,hidden=1"])[.processorModel] == "host")

        #expect(text(.processorFlags, set: ["+aes"], in: "host") == "host,flags=+aes")
        // "CPU is missing cputype"
        #expect(text(.processorFlags, set: ["+aes"], in: nil) == "kvm64,flags=+aes")
        #expect(text(.processorModel, set: "kvm64", in: "host,flags=+aes") == "kvm64,flags=+aes")
        #expect(text(.processorModel, set: "kvm64", in: "host") == nil)
        #expect(text(.processorFlags, set: [], in: "kvm64,flags=+aes") == nil)
    }

    @Test func `the features that can be added while running, in any order`() {
        #expect(Configuration()[.hotplug] == ["network", "disk", "usb"])
        #expect(Configuration(["hotplug": "1"])[.hotplug] == ["network", "disk", "usb"])
        #expect(Configuration(["hotplug": "0"])[.hotplug] == [])
        #expect(Configuration(["hotplug": "cpu;disk,network"])[.hotplug] == ["network", "disk", "cpu"])
        #expect(text(.hotplug, set: [], in: nil) == "0")
        #expect(text(.hotplug, set: ["cpu", "usb", "network"], in: nil) == "network,usb,cpu")
        #expect(text(.hotplug, set: ["usb", "disk", "network"], in: "0") == nil)
    }

    @Test func `the order of start may be written bare`() {
        for text in ["1,up=30", "order=1,up=30", "up=30,order=1"] {
            let configuration = Configuration(["startup": text])
            #expect((configuration[.startupOrder], configuration[.startupDelay], configuration[.shutdownDelay]) == (1, 30, nil))
        }
        #expect(text(.startupOrder, set: 2, in: "order=1,up=30") == "order=2,up=30")
        #expect(text(.startupOrder, set: nil, in: "order=1,up=30") == "up=30")
        #expect(text(.startupOrder, set: 1, in: "up=30") == "1,up=30")
        #expect(text(.shutdownDelay, set: nil, in: "down=60") == nil)
    }

    /// Without the first of their values these options are refused, or mean nothing.
    @Test func `a device that is taken away goes whole`() {
        #expect(text(.randomSource, set: "", in: "/dev/urandom,max_bytes=1024,period=1000") == nil)
        #expect(text(.soundCard, set: "", in: "device=ich9-intel-hda,driver=spice") == nil)
        #expect(text(.memoryEncryption, set: "", in: "snp,allow-smt=0") == nil)
        #expect(text(.sharedFolder(of: "virtiofs0"), set: "", in: "photos,cache=always") == nil)
        #expect(text(.volume(of: "ide2"), set: "", in: "none,media=cdrom") == nil)
        #expect(text(.watchdogModel, set: "", in: "i6300esb,action=reset") == nil)
    }

    @Test func `a device is written the way Proxmox wants it`() {
        #expect(text(.soundCard, set: "AC97", in: nil) == "device=AC97")
        #expect(text(.randomSource, set: "/dev/urandom", in: nil) == "/dev/urandom")
        #expect(text(.watchdogModel, set: "i6300esb", in: nil) == "i6300esb")
        #expect(text(.watchdogAction, set: "reset", in: nil) == "i6300esb,action=reset")
        #expect(Configuration(["watchdog": "action=reset"])[.watchdogModel] == "i6300esb")
        #expect(Configuration()[.watchdogModel] == "")
        #expect(text(.allowsMemoryDebugging, set: false, in: "std") == "std,no-debug=1")
        #expect(text(.serialNumber(of: "scsi0"), set: "A 1,b", in: "local-lvm:vm-110-disk-1") == "local-lvm:vm-110-disk-1,serial=A%201%2Cb")
        // From one way of naming a device to the other, in either order.
        #expect(text(.usbDevice(of: "usb0"), set: "", in: "046d:c52b,mapping=key,usb3=1") == "mapping=key,usb3=1")
        #expect(text(.deviceMapping(of: "usb0"), set: "key", in: "046d:c52b,usb3=1") == "046d:c52b,usb3=1,mapping=key")
    }

    @Test func `cloud-init's keys are escaped in the option itself`() {
        let keys = "ssh-ed25519 AAAA+b/c= moi@mac\nssh-rsa BBBB"
        let text = text(.cloudInitKeys, set: keys, in: nil)
        #expect(text == "ssh-ed25519%20AAAA%2Bb%2Fc%3D%20moi%40mac%0Assh-rsa%20BBBB")
        #expect(Configuration(["sshkeys": text ?? ""])[.cloudInitKeys] == keys)
        #expect(Configuration(["sshkeys": "100%"])[.cloudInitKeys] == "100%")
    }

    /// The field on screen starts with the stars Proxmox answers.
    @Test func `the stars of a hidden password never become a password`() {
        #expect(Configuration(["cipassword": "********** "])[.cloudInitPassword] == "**********")
        #expect(text(.cloudInitPassword, set: "**********s", in: "**********") == "s")
        #expect(text(.cloudInitPassword, set: "*********", in: "**********") == nil)
        #expect(text(.cloudInitPassword, set: "", in: "**********") == nil)
        #expect(text(.cloudInitPassword, set: "s*cret", in: nil) == "s*cret")
    }

    /// A field on screen reads its value again after each key.
    @Test func `what is being typed is read back as typed`() {
        for typed in ["Site", "Site\n", "Site\n\n", " Site"] {
            var configuration = Configuration(["description": "Site public\n"])
            configuration[.notes] = typed
            #expect(configuration[.notes] == typed)
        }
        #expect(Configuration(["description": "Site public\n\nSauvegarde le lundi\n"])[.notes] == "Site public\n\nSauvegarde le lundi")
        #expect(Configuration(["description": "Sans retour"])[.notes] == "Sans retour")
        #expect(text(.trunks(of: "net0"), set: "10,20", in: "virtio") == "virtio,trunks=10;20")
    }

    @Test func `lists are read with any separator`() {
        #expect(Configuration(["tags": "web;prod, eu"])[.tags] == ["web", "prod", "eu"])
        #expect(text(.tags, set: ["web", "prod"], in: nil) == "web;prod")
        #expect(text(.mountableSystems, set: ["nfs", "cifs"], in: "nesting=1") == "nesting=1,mount=nfs;cifs")
        #expect(text(.environment, set: ["LANG=fr_FR.UTF-8", "LIST=a b;c,d"], in: nil) == "LANG=fr_FR.UTF-8\0LIST=a b;c,d")
        #expect(Configuration(["env": "A=1\0B=x y;z"])[.environment] == ["A=1", "B=x y;z"])
    }
}
