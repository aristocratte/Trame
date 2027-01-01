import Foundation

nonisolated extension KnownSystem {
    /// Microsoft has many ways to name Windows: `Win11_25H2_French_x64.iso`, `fr-fr_windows_server_2022_x64_dvd.iso`, or its build and little else.
    ///
    /// `nil` for anything else.
    init?(windowsFile file: String) {
        let words = FileWords(file).inOrder
        let text = words.joined(separator: " ")
        // `virtio-win` holds the drivers.
        guard !words.contains("virtio"), text.firstMatch(of: /(^| )(windows|win(srv|server| pro)? ?(server|xp|[0-9]))|x(64|86)fre/) != nil else { return nil }

        if let ancient = Self.ancient.first(where: { words.contains($0.word) }) {
            self.init(name: ancient.name, release: ancient.release, guest: ancient.guest, hardware: .ancient)
            return
        }
        // `26100.1742.240906-0331.ge_release_svc_refresh_SERVER_EVAL_x64FRE_en-us.iso`
        let build = words.lazy.filter { $0.contains(".") }.compactMap { Int($0.prefix { $0 != "." }) }.first { (10_240..<40_000).contains($0) } ?? 0
        let edition = words.first { $0.wholeMatch(of: /[0-9]{2}h[12]/) != nil }?.uppercased() ?? (words.contains("ltsc") ? "LTSC" : nil)
        let version = text.firstMatch(of: /win(?:dows)?(?: pro)? ?(11|10|8|7)(?![0-9])/).map { String($0.1) } ?? (words.contains("server") ? nil : Self.version(ofBuild: build))
        if let version {
            self.init(name: "Windows", release: version, edition: edition, guest: "win\(version)", hardware: .ordinary, memory: 4096)
        } else if let year = text.firstMatch(of: /20(?:25|22|19|16|12)(?![0-9])/).flatMap({ Int($0.output) }) ?? Self.serverYears[build] {
            self.init(name: "Windows Server", release: String(year), guest: year > 2019 ? "win11" : year > 2012 ? "win10" : "win8", hardware: .ordinary, memory: 4096)
        } else {
            self.init(name: words.contains("server") ? "Windows Server" : "Windows", edition: edition, guest: "win11", hardware: .ordinary, memory: 4096)
        }
    }

    private static func version(ofBuild build: Int) -> String? {
        switch build {
        case 22_000...: "11"
        case 10_240...: "10"
        default: nil
        }
    }

    private static let serverYears = [26_100: 2025, 20_348: 2022, 17_763: 2019, 14_393: 2016]

    private static let ancient = [
        (word: "xp", name: "Windows", release: "XP", guest: "wxp"), (word: "vista", name: "Windows", release: "Vista", guest: "wvista"),
        (word: "2000", name: "Windows", release: "2000", guest: "w2k"), (word: "2003", name: "Windows Server", release: "2003", guest: "w2k3"),
        (word: "2008", name: "Windows Server", release: "2008", guest: "w2k8"),
    ]
}
