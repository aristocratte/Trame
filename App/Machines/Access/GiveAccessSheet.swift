import ProxmoxKit
import SwiftUI

/// Gives somebody a role on the machine: who first, then what they will be able to do.
struct GiveAccessSheet: View {
    let desk: AccessDesk
    let machine: Machine
    /// The one whose role changes. `nil` to give a new one.
    let replaced: AccessGrant?
    @State private var holder: AccessHolder?
    @State private var role: String?

    init(desk: AccessDesk, machine: Machine, replaced: AccessGrant?) {
        (self.desk, self.machine, self.replaced) = (desk, machine, replaced)
        _holder = State(initialValue: replaced?.holder)
        _role = State(initialValue: replaced?.role)
    }

    var body: some View {
        SheetFrame(
            title: holder.map { "Que pourra faire \($0.title)\u{00A0}?" } ?? "Donner un accès à \(machine.name)", symbol: "person.badge.key",
            confirmation: replaced == nil ? "Donner l’accès" : "Changer le rôle", isReady: holder != nil && role != nil && role != replaced?.role
        ) {
            guard let holder, let role else { return }
            if let replaced { desk.replace(replaced, with: role) } else { desk.give(role, to: holder) }
        } content: {
            switch desk.directory {
            case .pending: ProgressView().controlSize(.small).frame(maxWidth: .infinity, minHeight: 120)
            case .failed(let reason): Explanation(text: reason)
            case .ready(let directory):
                if let holder {
                    if let hidden = inherited(by: holder) {
                        Remark(text: "Remplacera «\u{00A0}\(desk.meaning(of: hidden.role)?.title ?? hidden.role)\u{00A0}», \(hidden.place.origin())")
                    } else if directory.unrestrictedTokens.contains(holder), let account = holder.account {
                        Remark(text: "Sans effet\u{00A0}: ce jeton a déjà tous les droits de \(account)")
                    }
                    RoleChoice(roles: directory.roles, taken: taken(by: holder), selection: $role)
                } else {
                    HolderChoice(holders: directory.others) { chosen in
                        withAnimation(Motion.layout) { holder = chosen }
                    }
                }
            }
        } aside: {
            if holder != nil, replaced == nil {
                Button("Choisir quelqu’un d’autre") {
                    withAnimation(Motion.layout) { (holder, role) = (nil, nil) }
                }
                .buttonStyle(.quiet)
                // Its words start where everything else does.
                .padding(.leading, -12)
            }
        }
    }

    /// What a role given here would hide: what they have on all machines or on the server. What a pool gives adds up.
    private func inherited(by holder: AccessHolder) -> AccessGrant? {
        desk.state.value?.first { $0.holder == holder && !$0.isOwn(to: machine) && !$0.path.hasPrefix("/pool") }
    }

    /// The roles they have here already, other than the one that changes.
    private func taken(by holder: AccessHolder) -> Set<String> {
        Set((desk.state.value ?? []).filter { $0.holder == holder && $0.isOwn(to: machine) && $0 != replaced }.map(\.role))
    }
}

/// Something to know before an access is given: it will not do what one may expect.
struct Remark: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.text)
            .foregroundStyle(Theme.warning)
            .fixedSize(horizontal: false, vertical: true)
    }
}
