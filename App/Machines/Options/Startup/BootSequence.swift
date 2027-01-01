import ProxmoxKit

/// What a virtual machine tries to start from, in order, followed by what it could start from.
nonisolated struct BootSequence: Hashable, Sendable {
    struct Device: Hashable, Identifiable, Sendable {
        /// Its slot: `scsi0`, `net0`.
        let id: String
        var isOn: Bool
    }

    private(set) var devices: [Device]

    /// Disks, drives, cards, then the devices of the host. A cloud-init drive never starts anything.
    init(in configuration: Configuration) {
        let disks = configuration.disks.filter { !$0.isCloudInit }
        let candidates = disks.filter { $0.use == .data }.map(\.id) + disks.filter { $0.use == .media }.map(\.id)
            + configuration.slots(of: "net")
            + configuration.slots(of: "usb").filter { configuration[.usbDevice(of: $0)] != "spice" }
            + configuration.slots(of: "hostpci")
        let chosen = configuration[.bootDevices].filter(candidates.contains)
        devices = chosen.map { Device(id: $0, isOn: true) } + candidates.filter { !chosen.contains($0) }.map { Device(id: $0, isOn: false) }
    }

    /// Those it tries.
    var order: [String] { devices.filter(\.isOn).map(\.id) }

    /// A device that has just been switched on is tried last.
    mutating func turn(_ device: Device.ID, on isOn: Bool) {
        guard let index = devices.firstIndex(where: { $0.id == device }), devices[index].isOn != isOn else { return }
        devices.remove(at: index)
        devices.insert(Device(id: device, isOn: isOn), at: order.count)
    }

    /// Only those it tries have a place to change.
    mutating func move(_ device: Device.ID, to place: Int) {
        guard let index = devices.firstIndex(where: { $0.id == device }), devices[index].isOn, order.indices.contains(place) else { return }
        devices.insert(devices.remove(at: index), at: place)
    }
}
