import Observation
import ProxmoxKit
import SwiftUI

/// The updates of one host: what there is, what it is good for, and how it gets there.
@Observable
final class UpdatesDesk {
    /// What matters most first.
    private(set) var families: Reading<[UpdateFamily]> = .pending
    private(set) var sources: Reading<PackageSources> = .pending
    private(set) var software: Reading<HostSoftware> = .pending
    private(set) var lastSearch: Date?
    /// By the package that leads each family, in the version that is on offer.
    private(set) var changelogs: [PackageUpdate: Reading<Changelog>] = [:]
    /// `nil` as long as nobody knows.
    private(set) var hasSubscription: Bool?
    /// The terminal where the updates are being installed.
    private(set) var installation: HostShell?
    /// What is being done: `Recherche de mises à jour`.
    private(set) var work: String?
    var refusal: String?
    let session: ServerSession
    let node: Node.ID

    init(_ session: ServerSession, node: Node.ID) { (self.session, self.node) = (session, node) }

    /// One for each host, kept as long as the app runs: an installation goes on when its page is left, and a changelog never changes.
    static func desk(for host: Host) -> UpdatesDesk {
        if let desk = known.first(where: { $0.session === host.session && $0.node == host.id }) { return desk }
        let desk = UpdatesDesk(host.session, node: host.id)
        // Of a server that was left, only an installation is worth keeping.
        known = known.filter { $0.session === host.session || $0.installation != nil } + [desk]
        return desk
    }

    private static var known: [UpdatesDesk] = []

    /// The hosts where a terminal is still installing, or may be: nothing says when the last package is in.
    static var underInstallation: [Node.ID] { known.filter { $0.installation?.call?.stage == .live }.map(\.node) }

    private var link: any UpdatesLink { session.link.parts.updates }

    func load() async {
        let (link, system, node) = (link, session.link.parts.system, node)
        async let updates = Reading { () async throws(ProxmoxError) in UpdateFamily.families(of: try await link.updates(of: node)).byImportance }
        async let sources = Reading { () async throws(ProxmoxError) in try await link.packageSources(of: node) }
        async let software = Reading { () async throws(ProxmoxError) in try await link.software(of: node) }
        async let search = try? link.lastUpdateSearch(for: node)
        async let subscription = try? system.subscription(of: node)
        let read = await (updates, sources, software, search, subscription)
        guard !Task.isCancelled else { return }
        (families, self.sources, self.software) = (read.0.over(families), read.1.over(self.sources), read.2.over(self.software))
        if let search = read.3 { lastSearch = search }
        hasSubscription = read.4.map { $0.state == .active }
    }

    // What changes

    /// How far the changelogs have been read.
    enum Inspection: Equatable {
        /// 0 to 1.
        case under(Double)
        case over
        /// None comes: the host cannot reach those who make the packages.
        case stuck
    }

    private(set) var inspection = Inspection.under(0)

    /// One after the other: the host fetches each of them from whoever makes the package.
    func readChangelogs() async {
        // A search changes the very files they are found with.
        guard work == nil, let families = families.value else { return }
        var failures = 0
        for (index, family) in families.enumerated() where changelogs[family.lead]?.value == nil {
            inspection = .under(Double(index) / Double(families.count))
            await readChangelog(of: family)
            if Task.isCancelled { return }
            failures = changelogs[family.lead]?.value == nil ? failures + 1 : 0
            if failures == 3 { return inspection = .stuck }
        }
        inspection = .over
    }

    func readChangelog(of family: UpdateFamily) async {
        let (link, node) = (link, node)
        let reading = await Reading { () async throws(ProxmoxError) in try await link.changelog(of: family, on: node) }
        if !Task.isCancelled { changelogs[family.lead] = reading }
    }

    /// As far as they are known.
    var news: UpdateNews {
        let families = families.value ?? []
        return UpdateNews(families: families, flaws: Dictionary(families.map { ($0.id, changelogs[$0.lead]?.value?.flaws ?? []) }) { $1 }, software: software.value)
    }

    // What can be asked

    /// - Parameter next: what was waiting for it.
    func search(then next: @escaping () -> Void = {}) {
        guard work == nil else { return }
        (work, refusal) = ("Recherche de mises à jour", nil)
        Task {
            let failure = await searchFailure()
            await load()
            work = nil
            if let failure { withAnimation(Motion.state) { refusal = failure } } else { next() }
        }
    }

    /// Why it has failed, `nil` when it has not. The task itself only says that apt failed: its log knows why.
    private func searchFailure() async -> String? {
        var task: TaskID?
        do throws(ProxmoxError) {
            let started = try await link.searchUpdates(for: node)
            task = started
            try await session.end(of: started)
            return nil
        } catch {
            guard case .rejected = error, let task, let log = try? await session.link.log(of: task) else { return error.explanation }
            return SearchFailure.reason(in: log) ?? error.explanation
        }
    }

    /// Proxmox does not install from a search that is three days old: another one comes first.
    func install() {
        let open = { [self] in installation = HostShell(.upgrade, on: node) }
        if Date.now.timeIntervalSince(lastSearch ?? .distantPast) < 2.9 * 86_400 { open() } else { search(then: open) }
    }

    func leaveInstallation() {
        installation?.hangUp()
        installation = nil
    }

    func restart() {
        ask { [session] _, node throws(ProxmoxError) in try await session.link.parts.overview.restart(node) }
    }

    /// Does something that is immediate, and reads again.
    func ask(_ request: @escaping (any UpdatesLink, Node.ID) async throws(ProxmoxError) -> Void) {
        refusal = nil
        Task {
            do throws(ProxmoxError) { try await request(link, node) } catch { withAnimation(Motion.state) { refusal = error.explanation } }
            await load()
        }
    }
}
