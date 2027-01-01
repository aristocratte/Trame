import ProxmoxKit
import SwiftUI

nonisolated struct GrantDraft: Hashable {
    /// `nil` to give a new one.
    let origin: AccessGrant?
    /// Chosen first.
    var holder: AccessHolder?
    var place = AccessPlace.machines
    var role: String?
    var reachesBelow = true

    init(for holder: AccessHolder? = nil) { (origin, self.holder) = (nil, holder) }

    init(_ grant: AccessGrant) { (origin, holder, place, role, reachesBelow) = (grant, grant.holder, grant.place, grant.role, grant.reachesBelow) }

    /// The new one is given before the old one is taken back, so that there is no moment without either.
    var changes: [AccountsChange] {
        guard let holder, let role else { return [] }
        let new = AccessGrant(path: place.path, holder: holder, role: role, reachesBelow: reachesBelow)
        guard let origin else { return [.give(new)] }
        return new == origin ? [] : [.give(new)] + (new.id == origin.id ? [] : [.revoke(origin)])
    }

    /// What it will stand in for there: of all that comes from above, the nearest.
    func hidden(in accounts: Accounts) -> AccessGrant? {
        accounts.grants.filter { $0.holder == holder && $0 != origin && $0.reachesBelow && $0.path != place.path && (place.path + "/").hasPrefix($0.path == "/" ? "/" : "\($0.path)/") }.max { $0.path.count < $1.path.count }
    }
}

/// Gives somebody a role somewhere: who first, then where, then what he will be able to do there.
struct GrantSheet: View {
    let desk: AccountsDesk
    let accounts: Accounts
    let snapshot: ClusterSnapshot
    @State var draft: GrantDraft
    /// A path that is in no list, typed by hand.
    @State private var isTyped = false

    var body: some View {
        let changes = draft.changes
        let obstacle = desk.obstacle(to: changes)
        SheetFrame(
            title: draft.holder.map { "Que pourra faire \($0.title)\u{00A0}?" } ?? "Donner un accès", symbol: "person.badge.key",
            confirmation: draft.origin == nil ? "Donner l’accès" : "Changer l’accès", isReady: !changes.isEmpty && obstacle == nil && pathCheck == .valid, width: 600
        ) {
            desk.send(changes, from: .grant(draft))
        } content: {
            if draft.holder == nil {
                let directory = AccessDirectory(accounts)
                HolderChoice(holders: directory.others.filter { !directory.unrestrictedTokens.contains($0) }) { chosen in withAnimation(Motion.layout) { draft.holder = chosen } }
            } else {
                Field(title: "Où") {
                    PickerField(title: "Où", selection: Binding { isTyped ? nil : draft.place } set: { choose($0) }, choices: places.map { Choice($0, $0.title(among: snapshot.machines)) } + [Choice(nil, "Un autre chemin")])
                    if isTyped { CheckedEntry(title: "Chemin", text: Binding { draft.place.path } set: { draft.place = AccessPlace($0) }, prompt: "/sdn/zones/lab", check: pathCheck) }
                }
                if let hidden = draft.hidden(in: accounts) {
                    Remark(text: "Remplacera «\u{00A0}\(accounts.meaning(of: hidden)?.title ?? hidden.role)\u{00A0}», \(hidden.place.origin(among: snapshot.machines))")
                }
                if let holder = draft.holder, let limit = changes.reduce(accounts, { $0.applying($1) }).limit(of: holder, in: desk.pools.value ?? []) { Remark(text: limit) }
                Field(title: "Quoi") { RoleChoice(roles: accounts.roles, taken: taken, place: draft.place, selection: $draft.role) }
                if draft.place.hasContents {
                    AdvancedFold { AnswerRow(title: "Aussi sur ce qu’il contient", symbol: "arrow.turn.down.right") { Switch(title: "Aussi sur ce qu’il contient", isOn: $draft.reachesBelow) } }
                }
                if let obstacle { Explanation(text: obstacle) }
            }
        } aside: {
            if draft.holder != nil, draft.origin == nil {
                Button("Choisir quelqu’un d’autre") { withAnimation(Motion.layout) { (draft.holder, draft.role) = (nil, nil) } }.buttonStyle(.quiet).padding(.leading, -12)
            }
        }
        .onAppear { isTyped = !places.contains(draft.place) }
    }

    /// From what is most often meant to what is seldom touched.
    private var places: [AccessPlace] {
        let storages = Set(snapshot.storages.map(\.name)).sorted().map { AccessPlace("/storage/\($0)") }
        let pools = (desk.pools.value ?? []).map { AccessPlace("/pool/\($0.id)") }
        return [.server, .machines] + snapshot.machines.map { .machine($0.id) } + [.storages] + storages + pools + snapshot.nodes.map { AccessPlace("/nodes/\($0.id)") }
            + ["/access", "/sdn", "/mapping"].map(AccessPlace.init)
    }

    private func choose(_ place: AccessPlace?) {
        isTyped = place == nil
        if let place { draft.place = place }
        // What it allowed elsewhere may be nothing here.
        let offered = accounts.roles.useful(at: draft.place)
        if !(offered.main + offered.others).contains(where: { $0.name == draft.role }) { draft.role = nil }
    }

    private var pathCheck: TypingCheck {
        !isTyped ? .valid : draft.place.path.wholeMatch(of: /(\/[A-Za-z0-9._\-]+)+/) != nil ? .valid : .unfinished("Un chemin de Proxmox, comme /sdn/zones/lab")
    }

    /// The roles he has there already, other than the one that changes.
    private var taken: Set<String> { Set(accounts.grants.filter { $0.holder == draft.holder && $0.path == draft.place.path && $0 != draft.origin }.map(\.role)) }
}
