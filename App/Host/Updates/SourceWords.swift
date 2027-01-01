import Foundation
import ProxmoxKit

nonisolated extension PackageSource {
    /// What it brings, and from whom.
    var title: String {
        if let handle = standardHandle { return SourceOffer(handle: handle, isOn: isOn).title }
        guard origin?.hasPrefix("Debian") == true else { return origin ?? maker }
        let suite = suites.first ?? ""
        return suite.contains("security") ? "Debian, sécurité" : suite.hasSuffix("-updates") ? "Debian, corrections" : suite.hasSuffix("-backports") ? "Debian, versions plus récentes" : "Debian"
    }

    /// What is wrong with it as it is used, in French as far as it is known.
    var warnings: [String] {
        if !isOn { return [] }
        return remarks.map(SourceRemark.french) + (standardHandle.map { $0 == "test" || $0.hasSuffix("-test") } == true ? ["Des versions qui n’ont pas fini d’être essayées"] : [])
    }

    var detail: String { [addresses.joined(separator: " "), suites.joined(separator: " "), components.joined(separator: " ")].filter { !$0.isEmpty }.joined(separator: "   ") }

    /// What Proxmox would call it, when it is one of its own: `no-subscription`, `ceph-squid-enterprise`.
    private var standardHandle: String? {
        switch components.first {
        case "pve-enterprise": "enterprise"
        case "pve-no-subscription": "no-subscription"
        case "pvetest", "pve-test": "test"
        case let kind? where ["enterprise", "no-subscription", "test"].contains(kind):
            addresses.first?.firstMatch(of: /ceph-([a-z]+)/).map { "ceph-\($0.1)-\(kind)" }
        default: nil
        }
    }

    /// `https://pkgs.tailscale.com/stable/debian` → `tailscale.com`
    private var maker: String {
        let host = addresses.first.flatMap { URL(string: $0)?.host() } ?? addresses.first ?? file
        return host.replacing(/^(www|pkgs?|apt|packages|download|repo|deb)\./, with: "")
    }
}

nonisolated extension SourceOffer {
    var title: String {
        let kind = handle.hasSuffix("no-subscription") ? "sans abonnement" : handle.hasSuffix("enterprise") ? "avec abonnement" : "versions d’essai"
        // `ceph-squid-enterprise`
        let name = isCeph ? "Ceph \(handle.split(separator: "-")[1].capitalized)" : "Proxmox VE"
        return "\(name), \(kind)"
    }
}

/// What Proxmox finds wrong with a source, in French as far as it is known.
nonisolated enum SourceRemark {
    static func french(_ remark: String) -> String {
        if let suite = remark.firstMatch(of: /old suite '(.+)' configured/)?.1 { return "\(suite) est une ancienne version de Debian" }
        if let suite = remark.firstMatch(of: /suite '(.+)' should not be used in production/)?.1 { return "\(suite) n’est pas la version de Debian de ce serveur" }
        if remark.contains("name of the stable distribution") { return "Le nom de la version serait plus sûr que « stable », qui changera de lui-même" }
        return remark
    }
}

/// What apt says went wrong while it was asking the sources.
nonisolated enum SearchFailure {
    /// `Err:5 https://enterprise.proxmox.com/debian/pve bookworm InRelease`, and what is wrong with it on the next line. Otherwise `E: Failed to fetch …`.
    static func reason(in log: [String]) -> String? {
        let refused = zip(log, log.dropFirst()).compactMap { line, next -> String? in
            guard let address = line.firstMatch(of: /^Err:[0-9]+ (\S+)/)?.1 else { return nil }
            let words = next.split(separator: " ").prefix { !$0.hasPrefix("[IP") }.joined(separator: " ")
            return "\(URL(string: String(address))?.host() ?? String(address))\u{00A0}: \(words)"
        }
        if let first = refused.first { return first }
        return log.first { $0.hasPrefix("E: ") }.map { String($0.dropFirst(3)) }
    }
}

/// What keeps a host from getting the updates of Proxmox.
nonisolated enum SourceTrouble {
    case subscriptionMissing, noProxmox

    /// - Parameter hasSubscription: `nil` when nobody knows. Nothing is said then.
    init?(in sources: PackageSources, hasSubscription: Bool?) {
        if hasSubscription == false, sources.sources.contains(where: { $0.isOn && $0.needsSubscription }) { self = .subscriptionMissing } else if !sources.bringsProxmox { self = .noProxmox } else { return nil }
    }
}
