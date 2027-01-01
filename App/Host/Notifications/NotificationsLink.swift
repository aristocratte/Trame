import ProxmoxKit

/// What the server tells, and to whom.
nonisolated protocol NotificationsLink: Sendable {
    func notificationPlan() async throws(ProxmoxError) -> NotificationPlan
    func add(_ target: NotificationTarget, secrets: NotificationSecrets) async throws(ProxmoxError)
    func change(_ target: NotificationTarget, to new: NotificationTarget, secrets: NotificationSecrets) async throws(ProxmoxError)
    /// Refused as long as a rule leads there. Proxmox's own comes back as it was.
    func remove(_ target: NotificationTarget) async throws(ProxmoxError)
    /// Returns once a trial has left, and throws why it did not.
    func test(_ target: NotificationTarget.ID) async throws(ProxmoxError)

    func add(_ rule: NotificationRule) async throws(ProxmoxError)
    func change(_ rule: NotificationRule, to new: NotificationRule) async throws(ProxmoxError)
    /// Proxmox's own comes back as it was.
    func remove(_ rule: NotificationRule) async throws(ProxmoxError)

    func metricServers() async throws(ProxmoxError) -> [MetricServer]
    func add(_ server: MetricServer, token: String) async throws(ProxmoxError)
    func change(_ server: MetricServer, to new: MetricServer, token: String) async throws(ProxmoxError)
    func remove(_ server: MetricServer) async throws(ProxmoxError)
}

nonisolated extension ProxmoxClient: NotificationsLink {}
