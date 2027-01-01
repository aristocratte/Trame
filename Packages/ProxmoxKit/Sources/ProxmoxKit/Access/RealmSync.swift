import Foundation

/// What Proxmox takes from a directory, and what it does with it.
public struct RealmSync: Hashable, Sendable {
    public var scope = Scope.both
    /// Somebody new can enter at once.
    public var enablesNew = true
    /// What goes from here when it is no longer in the directory.
    public var removals: Set<Removal> = []

    /// `(objectClass=person)`. Empty: everybody.
    public var userFilter = ""
    public var groupFilter = ""
    /// Where groups are, when it is not where people are.
    public var groupBase = ""
    /// `inetorgperson, posixaccount`. Empty: what Proxmox usually looks for.
    public var userClasses = ""
    public var groupClasses = ""
    /// What names a group: `cn`.
    public var groupNameAttribute = ""
    /// Which attribute of the directory fills what: `email=mail,firstname=givenName`.
    public var attributes = Fields("")

    public enum Scope: String, CaseIterable, Hashable, Sendable { case users, groups, both }

    public enum Removal: String, CaseIterable, Hashable, Sendable {
        /// The account or the group itself.
        case entry
        /// Names, addresses and comments.
        case properties
        /// What had been granted to it.
        case acl
    }

    public init() {}
}

extension RealmSync {
    init(entry: Payload) throws(ProxmoxError) {
        func text(_ name: String) throws(ProxmoxError) -> String { try entry[name].decodeIfPresent() ?? "" }
        let usual = Fields(try text("sync-defaults-options"))
        scope = usual["scope"].flatMap(Scope.init) ?? .both
        enablesNew = usual["enable-new"] != "0"
        removals = Set((usual["remove-vanished"] ?? "").split(separator: ";").compactMap { Removal(rawValue: String($0)) })
        (userFilter, groupFilter, groupBase) = (try text("filter"), try text("group_filter"), try text("group_dn"))
        (userClasses, groupClasses, groupNameAttribute) = (try text("user_classes"), try text("group_classes"), try text("group_name_attr"))
        attributes = Fields(try text("sync_attributes"))
    }

    var options: [String: String] {
        [
            "sync-defaults-options": "scope=\(scope.rawValue),enable-new=\(enablesNew ? 1 : 0),remove-vanished=\(removals.text)",
            "filter": userFilter, "group_filter": groupFilter, "group_dn": groupBase, "user_classes": userClasses, "group_classes": groupClasses,
            "group_name_attr": groupNameAttribute, "sync_attributes": attributes.text,
        ]
    }
}

extension Set<RealmSync.Removal> {
    var text: String { isEmpty ? "none" : map(\.rawValue).sorted().joined(separator: ";") }
}

/// What a synchronisation has done to accounts and groups, or would do.
public struct RealmSyncReport: Hashable, Sendable {
    public let added: [AccessHolder]
    public let updated: [AccessHolder]
    public let removed: [AccessHolder]

    /// - Parameter log: of the task. `adding user 'camille@maison'`
    public init(log: [String]) {
        func holders(_ verbs: String...) -> [AccessHolder] {
            log.compactMap { line in
                guard let match = line.wholeMatch(of: /(\w+) (user|group) '(.+)'\s*/), verbs.contains(String(match.1)) else { return nil }
                return match.2 == "user" ? .user(String(match.3)) : .group(String(match.3))
            }
        }
        (added, updated, removed) = (holders("adding"), holders("updating", "overwriting"), holders("remove"))
    }

    public var isEmpty: Bool { added.isEmpty && updated.isEmpty && removed.isEmpty }
}
