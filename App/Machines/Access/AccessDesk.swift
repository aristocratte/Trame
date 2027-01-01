import Observation
import ProxmoxKit
import SwiftUI

/// One change to who can do what on a machine, applied at once.
nonisolated enum AccessChange: Hashable, Sendable {
    case give(String, AccessHolder)
    case revoke(AccessGrant)
}

/// Who can do what on the machine on show, and what is being changed in it.
@Observable
final class AccessDesk {
    let state: ServerValue<[AccessGrant], AccessChange>
    /// Everybody a role can be given to, and the roles.
    private(set) var directory: Reading<AccessDirectory> = .pending
    private let link: any ServerLink

    init(machine: Machine, link: any ServerLink) {
        self.link = link
        state = ServerValue(
            read: { () async throws(ProxmoxError) in try await link.grants(on: machine) },
            send: { (change, _, _) async throws(ProxmoxError) in
                switch change {
                case .give(let role, let holder): try await link.give(role, to: holder, on: machine)
                case .revoke(let grant): try await link.revoke(grant)
                }
            },
            apply: { $0.applying($1, on: machine) }
        )
    }

    func load() async {
        async let grants: Void = state.load()
        do { directory = .ready(try await link.accessDirectory()) } catch { directory = .failed(error.explanation) }
        await grants
    }

    var roles: [AccessRole] { directory.value?.roles ?? [] }

    /// `nil` when the account may not read the roles.
    func meaning(of role: String) -> RoleMeaning? {
        roles.first { $0.name == role }.map { RoleMeaning($0, among: roles) }
    }

    func give(_ role: String, to holder: AccessHolder) {
        withAnimation(Motion.layout) { state.ask([.give(role, holder)]) }
    }

    /// Gives the new one before taking the old one back, so that there is no moment without either.
    func replace(_ grant: AccessGrant, with role: String) {
        withAnimation(Motion.layout) { state.ask([.give(role, grant.holder), .revoke(grant)]) }
    }

    func revoke(_ grant: AccessGrant) {
        withAnimation(Motion.layout) { state.ask([.revoke(grant)]) }
    }
}

nonisolated extension [AccessGrant] {
    /// What a change makes of them. What is given on the machine replaces what the same holder gets from the machines or from the server above
    /// it, but not what a pool gives.
    func applying(_ change: AccessChange, on machine: Machine) -> [AccessGrant] {
        switch change {
        case .give(let role, let holder):
            let grant = AccessGrant(path: "/vms/\(machine.id)", holder: holder, role: role, reachesBelow: true)
            let own = filter { $0.isOwn(to: machine) && $0 != grant } + [grant]
            let above = filter { !$0.isOwn(to: machine) && ($0.holder != holder || $0.path.hasPrefix("/pool")) }
            // In the order the server gives them, so that nothing moves once it has answered.
            return own.sorted { ($0.holder.name, $0.role) < ($1.holder.name, $1.role) } + above
        case .revoke(let grant):
            // What it was hiding only shows once the server has been read again.
            return filter { $0 != grant }
        }
    }
}
