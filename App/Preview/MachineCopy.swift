import CryptoKit
import Foundation
import ProxmoxKit

/// A machine of the copy.
nonisolated struct MachineCopy: Sendable {
    let id: Machine.ID
    let kind: Machine.Kind
    /// As it is written: what the machine runs with from its next start.
    var configuration: Configuration
    /// `nil` while it is off.
    var run: Run?
    /// Newest first.
    var snapshots: [SnapshotCopy] = []
    var firewall = Firewall()
    var grants: [AccessGrant] = []
    /// What is being done to it.
    var hold: Hold?
    /// Whether it was on during the hour that was recorded. Nothing made in the copy was.
    var wasMeasured = false

    /// From a start to the next stop.
    struct Run: Sendable {
        /// What it started with, and what has been plugged in or taken out since.
        var configuration: Configuration
        var state = State.going
        var figures: Figures

        enum State: Sendable {
            case going
            case paused
            /// Its memory waits on this volume.
            case asleep(on: Volume.ID)
        }

        enum Figures: Sendable {
            /// With the size of the file system of a container, as long as it has not grown since.
            case measured(Machine.Load, fileSystem: Int64?)
            /// Nobody measures what is started in the copy.
            case unknown(since: Date)
        }
    }

    struct SnapshotCopy: Sendable {
        var snapshot: Snapshot
        let configuration: Configuration
        /// The volume that keeps its memory.
        var memory: Volume.ID?
    }

    /// Why nothing else can be done to it for now.
    enum Hold: Sendable {
        /// Written in its configuration, and shown: `backup`, `snapshot`…
        case lock(String)
        /// Its file is taken: whoever comes next waits for it in vain.
        case file
    }

    /// What it runs with, or would start with.
    var current: Configuration { run?.configuration ?? configuration }

    var isOn: Bool {
        switch run?.state {
        case .going, .paused: true
        case .asleep, nil: false
        }
    }

    var isAsleep: Bool { run != nil && !isOn }
    var isTemplate: Bool { configuration["template"] == "1" }

    /// `VM`, `CT`: how Proxmox calls it in its messages.
    var label: String { kind == .container ? "CT" : "VM" }

    var lock: String? {
        if case .lock(let name) = hold { return name }
        return isAsleep ? "suspended" : nil
    }

    func checkIsFree() throws(ProxmoxError) {
        if let lock { throw .rejected("\(label) is locked (\(lock))") }
        if hold != nil {
            let file = kind == .container ? "/run/lock/lxc/pve-config-\(id).lock" : "/var/lock/qemu-server/lock-\(id).conf"
            throw .rejected("can't lock file '\(file)' - got timeout")
        }
    }

    mutating func start() {
        run = Run(configuration: configuration, figures: .unknown(since: .now))
    }

    /// Writes an option and gives it to the machine at once.
    mutating func set(_ option: String, to value: String?) {
        configuration[option] = value
        run?.configuration[option] = value
    }

    /// Changes what is written about a volume, in what the machine runs with as in what waits.
    mutating func rewriteDisk(on volume: Volume.ID, _ change: (inout Fields) -> Void) {
        configuration.rewriteDisk(on: volume, change)
        run?.configuration.rewriteDisk(on: volume, change)
    }

    /// A device that is gone is no longer one to start from.
    mutating func forgetInBootOrder(_ slot: String) {
        // Without an order of its own, a virtual machine tries what it finds. A container has none.
        if configuration["boot"]?.hasPrefix("order=") == true { configuration[.bootDevices].removeAll { $0 == slot } }
    }

    /// Whether going back to a snapshot would need this volume.
    func isKept(_ volume: Volume.ID) -> Bool {
        snapshots.contains { $0.configuration.disks.contains { $0.volume == volume } }
    }
}

nonisolated extension Configuration {
    fileprivate mutating func rewriteDisk(on volume: Volume.ID, _ change: (inout Fields) -> Void) {
        for disk in disks where disk.volume == volume {
            var fields = Fields(self[disk.id] ?? "")
            change(&fields)
            self[disk.id] = fields.text
        }
    }
}

// Its configuration file.

nonisolated extension MachineCopy {
    /// Different as soon as anything about the machine is, like the one Proxmox makes from its file.
    var digest: String {
        let sections = [current.fileText, "[PENDING]", configuration.fileText] + snapshots.flatMap { ["[\($0.snapshot)]", $0.configuration.fileText] }
        return Insecure.SHA1.hash(data: Data(sections.joined(separator: "\n").utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

nonisolated extension Configuration {
    /// As in the file Proxmox keeps: the notes, then one option a line.
    var fileText: String {
        let notes = (self["description"] ?? "").trimmingCharacters(in: .newlines).split(separator: "\n", omittingEmptySubsequences: false)
            .map { "#" + ($0.addingPercentEncoding(withAllowedCharacters: .plainNotes) ?? "") }
        let lines = options.sorted { $0.key < $1.key }.filter { $0.key != "description" }.map { "\($0.key): \($0.value)" }
        return ((self["description"] == nil ? [] : notes) + lines).map { "\($0)\n" }.joined()
    }
}

private nonisolated extension CharacterSet {
    /// What Proxmox writes as it is in the notes: plain ASCII, without `:` and `%`, which mean something in the file.
    static let plainNotes = CharacterSet(charactersIn: " "..."~").subtracting(CharacterSet(charactersIn: ":%"))
}
