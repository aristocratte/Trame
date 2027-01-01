import Foundation
import ProxmoxKit

/// The packages of the copy: those that waited on 27 December, from sources that can be changed.
actor UpdatesCopy: UpdatesLink {
    private unowned let link: RecordedLink
    private var sources = RecordedUpdates.sources
    /// As of the last search.
    private var found = RecordedUpdates.all

    init(beside link: RecordedLink) { self.link = link }

    func updates(of node: Node.ID) -> [PackageUpdate] { found }
    func software(of node: Node.ID) -> HostSoftware { RecordedUpdates.software }
    func lastUpdateSearch(for node: Node.ID) async -> Date? { await link.book.records.filter { $0.kind == "aptupdate" }.compactMap(\.goodEnd).first }

    func searchUpdates(for node: Node.ID) async throws(ProxmoxError) -> TaskID {
        let asked = sources.filter(\.isOn)
        // The shop only knows who pays.
        let isKnown = try await link.parts.system.subscription(of: node).state == .active
        let refused = isKnown ? [] : asked.filter(\.needsSubscription)
        let lines = ["starting apt-get update"] + asked.enumerated().flatMap { index, source in
            let place = "\(index + 1) \(source.addresses[0]) \(source.suites[0]) InRelease"
            return refused.contains(source) ? ["Err:\(place)", "  401  Unauthorized [IP: 192.0.2.7 443]"] : ["Hit:\(place)"]
        } + ["Reading package lists..."] + refused.map { "E: The repository '\($0.addresses[0]) \($0.suites[0]) InRelease' is not signed." }
        return try await link.book.start("aptupdate", about: "", lasting: 3, writing: lines) { [weak self] () async throws(ProxmoxError) in
            guard refused.isEmpty else { throw .rejected("command 'apt-get update' failed: exit code 100") }
            await self?.find(from: asked)
        }
    }

    /// Nothing is known any more of what a source brought once it is switched off.
    private func find(from asked: [PackageSource]) {
        let makers = Set(asked.map { source in source.origin ?? (source.addresses[0].contains("tailscale") ? "Tailscale" : "cloudflared") })
        found = RecordedUpdates.all.filter { makers.contains($0.origin) }
    }

    func changelog(of family: UpdateFamily, on node: Node.ID) async throws(ProxmoxError) -> Changelog {
        guard (try? await Task.sleep(for: .seconds(0.08 * link.book.pace))) != nil else { throw .cancelled }
        return RecordedUpdates.changelog(of: family)
    }

    // Where they come from

    func packageSources(of node: Node.ID) -> PackageSources {
        PackageSources(sources: sources, offers: RecordedUpdates.offers.map { handle in SourceOffer(handle: handle, isOn: sources.first { $0.brings(handle) }?.isOn) })
    }

    func turn(_ source: PackageSource, on isOn: Bool, of node: Node.ID, among known: PackageSources) throws(ProxmoxError) {
        guard known.sources == sources else { throw .rejected("detected modified configuration - file changed by other user? Try again.") }
        sources = sources.map { $0.id == source.id ? $0.turned(isOn) : $0 }
    }

    func add(_ offer: SourceOffer, to node: Node.ID) {
        if sources.contains(where: { $0.brings(offer.handle) }) {
            sources = sources.map { $0.brings(offer.handle) ? $0.turned(true) : $0 }
        } else {
            let file = "/etc/apt/sources.list"
            sources.append(RecordedUpdates.source(offer.handle, file: file, index: sources.count { $0.file == file }, isOn: true))
        }
    }
}

nonisolated extension PackageSource {
    fileprivate func turned(_ isOn: Bool) -> PackageSource { PackageSource(file: file, index: index, addresses: addresses, suites: suites, components: components, isOn: isOn, origin: origin, remarks: remarks) }

    fileprivate func brings(_ handle: String) -> Bool {
        let source = RecordedUpdates.source(handle, file: file, index: index, isOn: isOn)
        return addresses == source.addresses && components == source.components
    }
}

nonisolated extension RecordedUpdates {
    static let offers = ["enterprise", "no-subscription", "test"] + ["quincy", "reef", "squid"].flatMap { name in ["enterprise", "no-subscription", "test"].map { "ceph-\(name)-\($0)" } }

    static let sources: [PackageSource] = {
        func debian(_ index: Int, _ address: String, _ suite: String) -> PackageSource {
            PackageSource(file: "/etc/apt/sources.list", index: index, addresses: [address], suites: [suite], components: ["main", "contrib"], isOn: true, origin: "Debian")
        }
        func other(_ name: String, _ address: String, _ suite: String) -> PackageSource {
            PackageSource(file: "/etc/apt/sources.list.d/\(name).list", index: 0, addresses: [address], suites: [suite], components: ["main"], isOn: true, origin: nil)
        }
        return [
            debian(0, "http://ftp.fr.debian.org/debian", "bookworm"), debian(1, "http://ftp.fr.debian.org/debian", "bookworm-updates"), debian(2, "http://security.debian.org", "bookworm-security"),
            source("no-subscription", file: "/etc/apt/sources.list", index: 3, isOn: true), source("ceph-quincy-enterprise", file: "/etc/apt/sources.list.d/ceph.list", index: 0, isOn: false),
            other("cloudflared", "https://pkg.cloudflare.com/cloudflared", "any"), source("enterprise", file: "/etc/apt/sources.list.d/pve-enterprise.list", index: 0, isOn: false),
            other("tailscale", "https://pkgs.tailscale.com/stable/debian", "bookworm"),
        ]
    }()

    /// One that Proxmox knows by name: `no-subscription`, `ceph-squid-enterprise`.
    static func source(_ handle: String, file: String, index: Int, isOn: Bool) -> PackageSource {
        let offer = SourceOffer(handle: handle, isOn: nil)
        let parts = handle.split(separator: "-", maxSplits: 2).map(String.init)
        let (folder, component) = offer.isCeph ? ("ceph-\(parts[1])", parts[2]) : ("pve", handle == "test" ? "pvetest" : "pve-\(handle)")
        let host = offer.needsSubscription ? "https://enterprise.proxmox.com" : "http://download.proxmox.com"
        return PackageSource(file: file, index: index, addresses: ["\(host)/debian/\(folder)"], suites: ["bookworm"], components: [component], isOn: isOn, origin: "Proxmox")
    }

    static let software: HostSoftware = {
        let versions = [
            ("proxmox-ve", "8.3.0"), ("pve-manager", "8.4.21"), ("proxmox-kernel-helper", "8.1.0"), ("proxmox-kernel-6.8", "6.8.12-4"), ("proxmox-kernel-6.8.12-4-pve-signed", "6.8.12-4"), ("ceph-fuse", "17.2.7-pve3"),
            ("corosync", "3.1.7-pve3"), ("criu", "3.17.1-2"), ("ifupdown2", "3.2.0-1+pmx11"), ("ksm-control-daemon", "1.5-1"), ("libjs-extjs", "7.0.0-5"), ("libknet1", "1.28-pve1"), ("libproxmox-acme-perl", "1.5.1"),
            ("libpve-access-control", "8.2.2"), ("libpve-common-perl", "8.3.1"), ("libpve-guest-common-perl", "5.2.2"), ("libpve-storage-perl", "8.3.6"), ("lxc-pve", "6.0.0-1"), ("lxcfs", "6.0.0-pve2"),
            ("novnc-pve", "1.6.0-2"), ("proxmox-backup-client", "3.2.9-1"), ("proxmox-firewall", "0.6.0"), ("pve-cluster", "8.0.10"), ("pve-container", "5.2.7"), ("pve-edk2-firmware", "4.2025.02-4"),
            ("pve-firewall", "5.1.2"), ("pve-ha-manager", "4.0.6"), ("pve-qemu-kvm", "9.2.0-7"), ("qemu-server", "8.3.14"), ("smartmontools", "7.3-pve1"), ("swtpm", "0.8.0+pve1"), ("vncterm", "1.8.0"), ("zfsutils-linux", "2.2.6-pve1"),
        ]
        let running = ["proxmox-ve": "6.8.12-4-pve", "pve-manager": "8.4.21/2606ac850d46da29"]
        return HostSoftware(components: versions.map { .init(name: $0.0, version: DebianVersion($0.1), running: running[$0.0]) }, runningKernel: running["proxmox-ve"])
    }()

    /// Made up: what the makers of these packages usually write.
    static func changelog(of family: UpdateFamily) -> Changelog {
        let date = Date(timeIntervalSince1970: 1_797_000_000)
        let update = family.lead
        guard update.installed?.text.replacing(/\+b[0-9]+$/, with: "") != update.available.text.replacing(/\+b[0-9]+$/, with: "") else { return Changelog(entries: []) }
        let changes: [Changelog.Change] = switch update.name {
        case _ where family.isKernel: [.init("update sources to Ubuntu-6.8.0-130.130"), .init("cherry-pick fixes for:"), .init(depth: 1, "KVM: x86: use-after-free when a guest is reset (CVE-2026-90011)"), .init(depth: 1, "net: bridge: out-of-bounds read on malformed frames (CVE-2026-90012, CVE-2026-90013)"), .init("fix a regression with NVMe drives that go to sleep")]
        case "libssl3": [.init("Import the new upstream patch release"), .init(depth: 1, "CVE-2026-90021 (Heap buffer over-read while parsing a certificate)"), .init(depth: 1, "CVE-2026-90022 (Excessive time spent checking a key)")]
        case "libc6": [.init("Fix a buffer overflow in getaddrinfo with long names (CVE-2026-90031)."), .init("Refresh the list of locales.")]
        case "libexpat1", "libxml2", "smbclient", "python3.11", "rsync", "bind9-host": [.init("Non-maintainer upload by the Security Team."), .init("Fix a crash on malformed input, which could be used to run code (CVE-2026-900\(40 + update.name.utf8.count)).")]
        case "tailscale", "cloudflared": [.init("New upstream release.")]
        default: [.init("Fix several bugs that were reported in the stable release.")]
        }
        return Changelog(entries: [.init(version: update.available, date: date, changes: changes)])
    }
}
