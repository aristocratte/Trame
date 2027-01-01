import ProxmoxKit

/// A disk that Proxmox is asked to make: `local-lvm:32` is 32 GiB on `local-lvm`.
nonisolated struct DiskRequest: Hashable, Sendable {
    var storage: String
    /// In whole GiB.
    var size: Int

    init(storage: String, size: Int) {
        self.storage = storage
        self.size = size
    }

    /// `nil` for a volume that exists.
    init?(volume: String) {
        guard let match = volume.wholeMatch(of: /([^:\/]+):([0-9]+)/), let size = Int(match.2) else { return nil }
        self.init(storage: String(match.1), size: size)
    }

    var volume: String { "\(storage):\(size)" }

    var bytes: Int64 { Int64(size) << 30 }
}

extension Configuration {
    /// Plugs a part in, in the place of `old` when its slot has changed.
    ///
    /// For a volume that was unplugged, its `unused0` entry has to stay as it is. Proxmox forgets it by itself, and asking for its removal is asking to destroy the volume.
    nonisolated mutating func plug(_ part: PartDraft, inPlaceOf old: String? = nil) {
        if let old { self[old] = nil }
        self[part.slot] = part.text
    }
}
