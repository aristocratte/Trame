import ProxmoxKit

/// What a server answers about itself rather than about a machine, one subject at a time: a page only knows the part it is about.
nonisolated struct ServerParts: Sendable {
    /// What few people ask of a machine: what is inside it, its monitor.
    let machines: any MachineExtrasLink
    let overview: any HostOverviewLink
    let shell: any HostShellLink
    let network: any HostNetworkLink
    let disks: any HostDisksLink
    let storages: any StorageSetupLink
    let backupJobs: any BackupJobsLink
    let firewall: any ServerFirewallLink
    let accounts: any AccountsLink
    let notifications: any NotificationsLink
    let updates: any UpdatesLink
    let system: any HostSystemLink
}

nonisolated extension ProxmoxClient {
    /// The real server answers for all of them.
    var parts: ServerParts {
        ServerParts(
            machines: self, overview: self, shell: self, network: self, disks: self, storages: self, backupJobs: self, firewall: self, accounts: self,
            notifications: self, updates: self, system: self
        )
    }
}
