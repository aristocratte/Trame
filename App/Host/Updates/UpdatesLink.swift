import Foundation
import ProxmoxKit

/// The packages of a host: those that can be updated, and where they come from.
nonisolated protocol UpdatesLink: Sendable {
    func updates(of node: Node.ID) async throws(ProxmoxError) -> [PackageUpdate]
    func searchUpdates(for node: Node.ID) async throws(ProxmoxError) -> TaskID
    func lastUpdateSearch(for node: Node.ID) async throws(ProxmoxError) -> Date?
    func changelog(of family: UpdateFamily, on node: Node.ID) async throws(ProxmoxError) -> Changelog
    func software(of node: Node.ID) async throws(ProxmoxError) -> HostSoftware

    func packageSources(of node: Node.ID) async throws(ProxmoxError) -> PackageSources
    func turn(_ source: PackageSource, on isOn: Bool, of node: Node.ID, among known: PackageSources) async throws(ProxmoxError)
    func add(_ offer: SourceOffer, to node: Node.ID) async throws(ProxmoxError)
}

nonisolated extension ProxmoxClient: UpdatesLink {}

nonisolated extension UpdatesLink {
    /// From the sources that ask for a subscription to those that bring the same without one. These are there before the others go: the host is never left without any.
    func leaveSubscriptionSources(of node: Node.ID) async throws(ProxmoxError) {
        var known = try await packageSources(of: node)
        for offer in known.offers where offer.needsSubscription && offer.isOn == true { try await add(offer.free, to: node) }
        for _ in known.sources {
            // Each change makes what was read before out of date.
            known = try await packageSources(of: node)
            guard let source = known.sources.first(where: { $0.needsSubscription && $0.isOn }) else { return }
            try await turn(source, on: false, of: node, among: known)
        }
    }
}
