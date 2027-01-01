import Foundation

/// A notification as Proxmox writes it, to see what a webhook would make of it.
public struct NotificationExample: Hashable, Sendable {
    public var title: String
    public var message: String
    public var severity: NotificationSeverity
    public var date: Date
    /// `type`, `hostname`, `job-id`
    public var fields: [String: String]

    /// A backup that did not work, with the beginning of what Proxmox tells of it.
    public static func failedBackup(of machine: String, on host: String, at date: Date) -> NotificationExample {
        NotificationExample(
            title: "vzdump backup status (\(host)): backup failed",
            message: """
                Details
                =======
                VMID    Name    Status    Time    Size    Filename
                109     \(machine)     err       2s      0 B     null

                Total running time: 2s
                Total size: 0 B

                Logs
                ====
                109: ERROR: Backup of VM 109 failed - No space left on device
                """,
            severity: .error, date: date, fields: ["type": "vzdump", "hostname": host]
        )
    }

    fileprivate func values(knowing secrets: [String]) -> JSONValue {
        .object([
            "title": .string(title), "message": .string(message), "severity": .string(severity.rawValue), "timestamp": .integer(Int64(date.timeIntervalSince1970)),
            "fields": .object(fields.mapValues(JSONValue.string)), "secrets": .object(Dictionary(secrets.map { ($0, .string(Webhook.mask)) }) { first, _ in first }),
        ])
    }
}

extension Webhook {
    static let mask = "••••••"

    /// What would leave for a notification, its secrets hidden.
    public func filled(for example: NotificationExample) throws(MessageTemplate.Flaw) -> Webhook {
        let values = example.values(knowing: secrets)
        var filled = self
        filled.address = try MessageTemplate(address).filled(with: values)
        for index in headers.indices { filled.headers[index].value = try MessageTemplate(headers[index].value).filled(with: values) }
        filled.body = try MessageTemplate(body).filled(with: values)
        return filled
    }
}
