/// A key that goes down or up, as the machine is told.
struct RemoteStroke: Equatable, Sendable {
    /// What it types with what is held.
    var key: RemoteKey
    /// `nil` for a machine that only wants to know what a key types.
    var place: ScanCode?
    var isDown = true
    /// What it types alone, when that is something else.
    var bare: RemoteKey?

    /// Proxmox can give QEMU a keyboard of its own. It looks for a key by its name then, and only finds the one to let go of by what it types alone.
    var up: RemoteStroke { RemoteStroke(key: bare ?? key, place: place, isDown: false) }

    var bytes: [UInt8] {
        guard let place else { return [4, isDown ? 1 : 0, 0, 0] + key.keysym.wire }
        return [255, 0, 0, isDown ? 1 : 0] + key.keysym.wire + UInt32(place.rawValue).wire
    }
}
