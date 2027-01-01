import ProxmoxKit

nonisolated extension RecordedLink {
    /// Each part of the server is a copy of its own. They all share the book of its tasks.
    var parts: ServerParts {
        made.withLock { made in
            if let made { return made }
            let parts = ServerParts(
                machines: self, overview: OverviewCopy(beside: self), shell: ShellCopy(beside: self), network: NetworkCopy(beside: self), disks: DisksCopy(beside: self), storages: self,
                backupJobs: BackupJobsCopy(beside: self), firewall: FirewallCopy(beside: self), accounts: AccountsCopy(beside: self),
                notifications: NotificationsCopy(beside: self), updates: UpdatesCopy(beside: self), system: SystemCopy(beside: self)
            )
            made = parts
            return parts
        }
    }
}
