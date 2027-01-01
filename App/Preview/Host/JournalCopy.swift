import Foundation
import ProxmoxKit

/// The journal of the copy: a quiet day, made up, then what is done to it.
nonisolated struct JournalScript: Sendable {
    private struct Entry {
        let date: Date
        let service: HostService.ID?
        let program: String
        let message: String
    }

    private let born = Date.now
    private var entries: [Entry]

    init() {
        let born = born
        entries = Self.day.map { Entry(date: born.addingTimeInterval(-$0.minutes * 60), service: $0.service, program: $0.program, message: $0.message) }.sorted { $0.date < $1.date }
    }

    mutating func write(_ message: String, by program: String, about service: HostService.ID) { entries.append(Entry(date: .now, service: service, program: program, message: message)) }

    func lines(for query: JournalQuery, in zone: TimeZone) -> [JournalLine] {
        // Somebody looks at a server from time to time: it goes on being written while it is read.
        let visits = (1...).lazy.map { born.addingTimeInterval(Double($0) * 21) }.prefix { $0 < .now }
        let later = visits.map { Entry(date: $0, service: "pvedaemon", program: "pvedaemon", message: "<root@pam> successful auth for user 'root@pam'") }
        return (entries + later).sorted { $0.date < $1.date }.filter { entry in
            (query.service == nil || entry.service == query.service) && (query.since.map { entry.date >= $0 } ?? true) && (query.until.map { entry.date < $0 } ?? true)
        }.map { entry in
            let style = Date.FormatStyle(locale: Locale(identifier: "en_US_POSIX"), timeZone: zone)
            let time = entry.date.formatted(style.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).second(.twoDigits).locale(Locale(identifier: "fr_FR")))
            return JournalLine(day: "\(entry.date.formatted(style.month(.abbreviated))) \(entry.date.formatted(style.day(.defaultDigits)))", time: time, program: entry.program, message: entry.message)
        }
    }

    private static let day: [(minutes: Double, service: HostService.ID?, program: String, message: String)] = [
        (1500, "cron", "CRON", "(root) CMD (cd / && run-parts --report /etc/cron.hourly)"), (1320, "pvescheduler", "pvescheduler", "starting task UPID:aris:0021F7A1:0E10B3C2:6B2F1A40:vzdump:110:root@pam:"),
        (1319.8, "pvescheduler", "pvescheduler", "INFO: Starting Backup of VM 110 (qemu)"), (1301, "pvescheduler", "pvescheduler", "INFO: Finished Backup of VM 110 (00:18:42)"), (1300.9, "postfix", "postfix/qmgr", "4F2E81A0C3: from=<root@aris.lan>, size=5512, nrcpt=1 (queue active)"),
        (1300.8, "postfix", "postfix/smtp", "4F2E81A0C3: to=<admin@example.org>, relay=mail.example.org[192.0.2.25]:587, delay=0.7, status=sent (250 2.0.0 Ok: queued as 9B1C)"),
        (1080, nil, "systemd", "Starting apt-daily.service - Daily apt download activities..."), (1079.9, nil, "systemd", "Finished apt-daily.service - Daily apt download activities."),
        (1020, nil, "pveupdate", "<root@pam> starting task UPID:aris:0029A489:0F29D5D6:6B308956:aptupdate::root@pam:"), (1019.6, nil, "pveupdate", "update new package list: /var/lib/pve-manager/pkgupdates"),
        (1019.5, nil, "pveupdate", "<root@pam> end task UPID:aris:0029A489:0F29D5D6:6B308956:aptupdate::root@pam: OK"), (900, "chrony", "chronyd", "Selected source 192.0.2.123 (2.debian.pool.ntp.org)"),
        (822, "sshd", "sshd", "Connection closed by authenticating user root 192.168.1.40 port 52114 [preauth]"), (821.7, "sshd", "sshd", "Failed password for root from 192.168.1.40 port 52116 ssh2"),
        (821.5, "sshd", "sshd", "Accepted publickey for root from 192.168.1.40 port 52118 ssh2: ED25519"), (821.4, nil, "systemd-logind", "New session 412 of user root."), (780, nil, "systemd-logind", "Session 412 logged out. Waiting for processes to exit."),
        (720, "pvestatd", "pvestatd", "status update time (8.214 seconds)"), (719, nil, "kernel", "perf: interrupt took too long (3142 > 3131), lowering kernel.perf_event_max_sample_rate to 63000"),
        (610, nil, "smartd", "Device: /dev/nvme0n1, number of Error Log entries increased from 214 to 215"), (540, "pvedaemon", "pvedaemon", "<root@pam> starting task UPID:aris:0021AA01:0E2119C2:6B2F5A40:vzstart:108:root@pam:"),
        (539.9, nil, "kernel", "vmbr0: port 4(fwpr108p0) entered blocking state"), (539.8, nil, "kernel", "vmbr0: port 4(fwpr108p0) entered forwarding state"), (539.7, "pvedaemon", "pvedaemon", "<root@pam> end task UPID:aris:0021AA01:0E2119C2:6B2F5A40:vzstart:108:root@pam: OK"),
        (360, "cron", "CRON", "(root) CMD (cd / && run-parts --report /etc/cron.hourly)"), (300, "pveproxy", "pveproxy", "worker 1482 finished"), (299.9, "pveproxy", "pveproxy", "starting 1 worker(s)"), (299.8, "pveproxy", "pveproxy", "worker 90311 started"),
        (120, "pvestatd", "pvestatd", "unable to read tail (got 0 bytes)"), (45, "pvedaemon", "pvedaemon", "<root@pam> successful auth for user 'root@pam'"), (12, "pve-firewall", "pve-firewall", "status update OK"), (3, "pvedaemon", "pvedaemon", "<root@pam> successful auth for user 'root@pam'"),
    ]
}
