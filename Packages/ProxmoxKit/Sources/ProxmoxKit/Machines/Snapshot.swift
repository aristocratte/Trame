import Foundation

/// A machine's disks and settings at one moment.
public struct Snapshot: Hashable, Sendable, Identifiable {
    /// Its name, unique for a machine.
    public let id: String
    public let takenAt: Date
    public let notes: String?
    /// A virtual machine resumes where it was instead of starting again.
    public let holdsMemory: Bool
    /// The snapshot the machine came from when this one was taken.
    public let parent: Snapshot.ID?

    public init(id: String, takenAt: Date, notes: String?, holdsMemory: Bool, parent: Snapshot.ID? = nil) {
        self.id = id
        self.takenAt = takenAt
        self.notes = notes
        self.holdsMemory = holdsMemory
        self.parent = parent
    }

    /// Proxmox only takes letters, digits, dashes and underscores, starting with a letter. `current` is its own.
    public static func isValid(name: String) -> Bool {
        name.count <= 40 && name.wholeMatch(of: /[A-Za-z][A-Za-z0-9_-]+/) != nil && name.lowercased() != "current"
    }
}

extension ProxmoxClient {
    /// Newest first.
    public func snapshots(of machine: Machine) async throws(ProxmoxError) -> [Snapshot] {
        var snapshots: [Snapshot] = []
        for entry in try await api.call(.get, machine.path + ["snapshot"]).elements() {
            // The present is in the list too, under the name `current` and without a date.
            guard let date: Date = try entry["snaptime"].decodeIfPresent() else { continue }
            let notes = (try entry["description"].decodeIfPresent() as String?)?.trimmingCharacters(in: .whitespacesAndNewlines)
            snapshots.append(Snapshot(
                id: try entry["name"].decode(), takenAt: date, notes: notes == "" ? nil : notes,
                holdsMemory: try entry["vmstate"].decodeIfPresent() ?? false, parent: try entry["parent"].decodeIfPresent()
            ))
        }
        return snapshots.sorted { ($0.takenAt, $0.id) > ($1.takenAt, $1.id) }
    }

    public func write(notes: String, on snapshot: Snapshot.ID, of machine: Machine) async throws(ProxmoxError) {
        try await api.call(.put, machine.path + ["snapshot", snapshot, "config"], ["description": notes])
    }
}
