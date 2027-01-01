import Foundation

/// What the name of a file says of the system in it: `debian-13-standard_13.6-1_amd64.tar.zst`, `Win11_25H2_French_x64.iso`.
nonisolated struct KnownSystem: Hashable, Sendable {
    /// As people write it: `Rocky Linux`. The name of the file itself when nobody knows it.
    let name: String
    /// All the file says of its version: `22.04.5`. `nil` when it says nothing.
    var release: String?
    /// Which one of the same version: `Serveur`, `GNOME`.
    var edition: String?
    /// Of the image rather than of the system, for a template: `13.6`, or the day it was made, `20261105`.
    var image: String?
    /// What Proxmox calls it in a virtual machine: `l26`, `win11`.
    var guest = "l26"
    var hardware = Hardware.virtIO
    /// In MiB, when it takes more than usual.
    var memory: Int?
    /// What it is there for, when it comes with something ready to use.
    var application: Application?

    /// The newest on which it finds its disk and its network by itself.
    enum Hardware: Sendable {
        case virtIO
        /// SATA, and a network card everybody knows.
        case ordinary
        /// IDE, from before the others.
        case ancient
    }

    /// The part of its version that matters: `22.04`.
    var version: String? {
        release?.split(separator: ".").prefix(2).joined(separator: ".")
    }

    /// `Debian 13`, `Ubuntu 22.04.5`
    var title: String { [name, release].compactMap(\.self).joined(separator: " ") }

    var isWindows: Bool { guest.hasPrefix("w") }

    /// What tells it from the others of the same name and version. `nil` when nothing has to.
    func nuance(among others: [KnownSystem]) -> String? {
        let twins = others.filter { $0.name == name && $0.version == version }
        let telling = [\KnownSystem.release, \.edition, \.image].first { detail in Set(twins.map { $0[keyPath: detail] }).count > 1 }
        return telling.flatMap { self[keyPath: $0] }.map { Self.month(of: $0) ?? $0 }
    }

    /// When its image was made: `avr. 2026`. For a system that has no versions, that is what there is to say.
    var month: String? { image.flatMap(Self.month) }

    /// From `20260420`.
    private static func month(of image: String) -> String? {
        guard let match = image.wholeMatch(of: /(20[0-9]{2})(0[1-9]|1[0-2])[0-3][0-9]/) else { return nil }
        let day = Calendar(identifier: .gregorian).date(from: DateComponents(year: Int(match.1), month: Int(match.2)))
        return day?.formatted(.dateTime.month().year().locale(.french))
    }

    /// Oldest first.
    static func areInOrder(_ one: KnownSystem, _ other: KnownSystem) -> Bool {
        let order = [\KnownSystem.release, \.image].lazy.map { (one[keyPath: $0] ?? "").compare(other[keyPath: $0] ?? "", options: .numeric) }
        return order.first { $0 != .orderedSame } == .orderedAscending
    }
}

nonisolated extension KnownSystem {
    init(file: String) {
        let words = FileWords(file)
        if let application = Application(file: file) {
            self.init(name: application.name, image: words.image, memory: application.memory, application: application)
        } else if let windows = KnownSystem(windowsFile: file) {
            self = windows
        } else if let (distribution, release) = Distribution.found(in: words) {
            let edition = Edition.all.first { !$0.words.isDisjoint(with: words.inOrder) }
            self.init(
                name: distribution.name, release: release.map(Self.spoken), edition: edition?.title, image: words.image,
                guest: distribution.guest(of: release), hardware: distribution.hardware,
                memory: distribution.memory ?? (edition?.isDesktop == true ? 4096 : nil), application: distribution.application
            )
        } else {
            self.init(name: file)
        }
    }

    /// `12.8` for `12.8.0`: nobody says the last one.
    private static func spoken(_ release: String) -> String {
        release.split(separator: ".").count > 2 && release.hasSuffix(".0") ? String(release.dropLast(2)) : release
    }
}

/// The words of a file's name, in lower case, without what it runs on.
nonisolated struct FileWords {
    let inOrder: [String]
    /// `13.6` in `debian-13-standard_13.6-1_amd64.tar.zst`: Proxmox ends the names of its templates with their own version.
    let image: String?

    init(_ file: String) {
        // `package_version_architecture`: only the first is about the system.
        let template = file.wholeMatch(of: /([^_]+)_([0-9][0-9.]*)[^_]*_[a-z0-9]+\.tar\..+/)
        image = template.map { String($0.2) }
        // `DVD-1` is the first disc, not the first version.
        let name = (template.map { String($0.1) } ?? file).lowercased().replacing(/(dvd|cd|disc)-[0-9]/) { $0.1 }
        // A dot only holds figures together.
        inOrder = name.matches(of: /v?[0-9]+(?:\.[0-9]+)+[a-z0-9]*|[a-z0-9]+/).map { String($0.output) }.filter { !Self.architectures.contains($0) }
    }

    /// `x86_64` is two words.
    private static let architectures: Set = ["amd64", "x64", "x86", "64", "64bit", "i386", "i686", "arm64", "aarch64"]

    /// `22.04.5`, `8.0` for `8.0u3`, `25.05` for `25.05.806192`. `nil` for a date, the number of a build, or `25h2`.
    static func release(_ word: some StringProtocol) -> String? {
        var parts: [Substring] = []
        for part in String(word).trimmingPrefix("v").split(separator: ".") {
            let figures = part.prefix(while: \.isASCIIDigit)
            guard !figures.isEmpty, figures.count < 5, figures.count == part.count || !parts.isEmpty else { break }
            parts.append(figures)
            if figures.count < part.count { break }
        }
        return parts.isEmpty ? nil : parts.joined(separator: ".")
    }
}

/// What a file says beyond the system and its version.
private nonisolated struct Edition {
    let title: String
    let words: Set<String>
    /// Windows and a browser take their share of memory.
    var isDesktop = false

    init(_ title: String, _ words: Set<String>, isDesktop: Bool = false) {
        (self.title, self.words, self.isDesktop) = (title, words, isDesktop)
    }

    /// What is installed matters more than how: `Fedora-KDE-Live` is KDE.
    static let all = [
        Edition("GNOME", ["gnome"], isDesktop: true), Edition("KDE", ["kde", "plasma", "plasma6"], isDesktop: true), Edition("Xfce", ["xfce"], isDesktop: true),
        Edition("Cinnamon", ["cinnamon"], isDesktop: true), Edition("MATE", ["mate"], isDesktop: true), Edition("LXQt", ["lxqt"], isDesktop: true),
        Edition("Bureau", ["desktop", "workstation"], isDesktop: true), Edition("Serveur", ["server"]), Edition("Minimal", ["minimal"]),
        Edition("Virt", ["virt"]), Edition("Extended", ["extended"]), Edition("Everything", ["everything"]), Edition("OpenRC", ["openrc"]),
        Edition("DVD", ["dvd", "dvd1"]), Edition("Réseau", ["netinst", "netinstall", "netboot", "boot", "bootonly"]),
    ]
}
