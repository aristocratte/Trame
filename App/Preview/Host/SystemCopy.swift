import Foundation
import ProxmoxKit

/// The system of the copy. Its services stop, its journal goes on, its files are written: only here.
actor SystemCopy: HostSystemLink {
    unowned let link: RecordedLink
    var services = SystemCopy.recordedServices
    var script = JournalScript()
    /// Certificates, and those who give them.
    var vault = CertificateVault()
    private var names = NameServers(addresses: ["1.1.1.1", "9.9.9.9"], domain: "lan")
    private var hosts = SystemCopy.recordedHosts
    private var zone = "Europe/Paris"
    private var paid = HostSubscription(state: .none, message: "There is no subscription key")
    private var start = HostStartup()
    private var options = { var options = ServerOptions(); options.keyboard = "fr"; return options }()

    init(beside link: RecordedLink) { self.link = link }

    // Services and journal

    func services(of node: Node.ID) -> [HostService] { services }

    func give(_ order: ServiceOrder, to service: HostService.ID, on node: Node.ID) async throws(ProxmoxError) -> TaskID {
        guard let known = services.first(where: { $0.id == service }) else { throw .invalid("service", "value '\(service)' does not have a value in the enumeration") }
        return try await link.book.start("srv\(order.rawValue)", about: service, lasting: 1.5, writing: []) { [weak self] () async throws(ProxmoxError) in
            if order == .stop, known.isEssential { throw .rejected("invalid service cmd '\(service) stop': refusing to stop essential service!") }
            await self?.finish(order, of: known)
        }
    }

    private func finish(_ order: ServiceOrder, of service: HostService) {
        services = services.map { $0.id == service.id ? HostService(id: $0.id, summary: $0.summary, state: order == .stop ? .stopped : .running, startsWithHost: $0.startsWithHost) : $0 }
        if order != .start { script.write("Stopped \(service.id).service - \(service.summary).", by: "systemd", about: service.id) }
        if order != .stop { script.write("Started \(service.id).service - \(service.summary).", by: "systemd", about: service.id) }
    }

    func journal(of node: Node.ID, _ query: JournalQuery, after mark: JournalPage.Mark?) -> JournalPage {
        let read = if case .count(let count)? = mark { count } else { 0 }
        let lines = script.lines(for: query, in: TimeZone(identifier: zone) ?? .current)
        return JournalPage(lines: Array(lines.dropFirst(read)), end: .count(lines.count))
    }

    // Names and time

    func nameServers(of node: Node.ID) -> NameServers { names }
    func hostsFile(of node: Node.ID) -> HostsFile { HostsFile(text: hosts) }
    func clock(of node: Node.ID) -> HostClock { HostClock(zone: zone, lead: 0.4) }

    func set(_ servers: NameServers, of node: Node.ID) throws(ProxmoxError) {
        if let index = servers.addresses.firstIndex(where: { !NameServers.isAddress($0) }) { throw .invalid("dns\(index + 1)", "invalid format - value does not look like a valid IP address") }
        names = servers
    }

    func write(hostsFile text: String, of node: Node.ID, over known: HostsFile) throws(ProxmoxError) {
        if known.text != hosts { throw .rejected("detected modified configuration - file changed by other user? Try again.") }
        switch HostsFile.faults(in: text).first?.reason {
        case .notAnAddress(let word): throw .invalid("data", "Invalid IP '\(word)'")
        case .notAName(let word): throw .invalid("data", "Invalid Hostname '\(word)'")
        case .nameless, nil: hosts = text
        }
    }

    func set(zone: String, of node: Node.ID) throws(ProxmoxError) {
        if TimeZone(identifier: zone) == nil { throw .invalid("timezone", "No such timezone") }
        self.zone = zone
    }

    // What is set once

    func subscription(of node: Node.ID) -> HostSubscription { paid }
    func checkSubscription(of node: Node.ID) {}
    func removeSubscription(of node: Node.ID) { paid = HostSubscription(state: .none, message: "There is no subscription key") }

    /// Any key will do, but the one that ends with nothing.
    func set(subscriptionKey key: String, of node: Node.ID) throws(ProxmoxError) {
        if key.hasSuffix("-0000000000") { throw .rejected("subscription key is not valid for this server") }
        paid = HostSubscription(state: .active, product: "Proxmox VE Community Subscription 1 CPU/year", key: key, ends: Date.now.addingTimeInterval(365 * 86_400), message: "Active")
    }

    func startup(of node: Node.ID) -> HostStartup { start }
    func set(_ startup: HostStartup, of node: Node.ID) { start = startup }
    func serverOptions() -> ServerOptions { options }
    func change(_ options: ServerOptions, from known: ServerOptions) { self.options = options }

    private static let recordedHosts = """
        127.0.0.1 localhost.localdomain localhost
        192.168.1.125 aris.lan aris

        # The following lines are desirable for IPv6 capable hosts

        ::1     ip6-localhost ip6-loopback
        fe00::0 ip6-localnet
        ff00::0 ip6-mcastprefix
        ff02::1 ip6-allnodes
        ff02::2 ip6-allrouters
        ff02::3 ip6-allhosts

        """

    /// One of them does not run: a server alone has nobody to be tied to.
    private static let recordedServices: [HostService] = [
        ("chrony", "chrony, an NTP client/server"), ("corosync", "Corosync Cluster Engine"), ("cron", "Regular background program processing daemon"), ("ksmtuned", "Kernel Samepage Merging (KSM) Tuning Daemon"),
        ("postfix", "Postfix Mail Transport Agent (instance -)"), ("pve-cluster", "The Proxmox VE cluster filesystem"), ("pve-firewall", "Proxmox VE firewall"), ("pve-ha-crm", "PVE Cluster HA Resource Manager Daemon"),
        ("pve-ha-lrm", "PVE Local HA Resource Manager Daemon"), ("pvedaemon", "PVE API Daemon"), ("pvefw-logger", "Proxmox VE firewall logger"), ("pveproxy", "PVE API Proxy Server"), ("pvescheduler", "Proxmox VE scheduler"),
        ("pvestatd", "PVE Status Daemon"), ("spiceproxy", "PVE SPICE Proxy Server"), ("sshd", "OpenBSD Secure Shell server"), ("systemd-journald", "Journal Service"),
    ].map { HostService(id: $0.0, summary: $0.1, state: $0.0 == "corosync" ? .stopped : .running, startsWithHost: $0.0 == "systemd-journald" ? nil : true) }
}
