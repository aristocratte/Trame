import Foundation
import ProxmoxKit

nonisolated extension Configuration {
    /// The snapshot the machine comes from. Proxmox keeps it among its options.
    var origin: Snapshot.ID? { self["parent"] }

    /// When the machine was created. Containers only remember it from Proxmox VE 9.
    var birth: Date? {
        self["meta"].flatMap { Fields($0)["ctime"] }.flatMap(Double.init).map { Date(timeIntervalSince1970: $0) }
    }
}

nonisolated extension Date {
    /// `62 j`, `3 h`: how long ago it was.
    var age: String { Duration.seconds(max(0, -timeIntervalSinceNow)).coarse }

    /// `il y a 62 j`
    var ago: String { timeIntervalSinceNow > -60 ? "à l’instant" : "il y a \(age)" }
}
