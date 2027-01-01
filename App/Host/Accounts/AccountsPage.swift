import ProxmoxKit
import SwiftUI

/// Who may enter the server, and do what.
struct AccountsPage: View {
    let host: Host
    @Environment(ServerLibrary.self) private var library: ServerLibrary?

    var body: some View {
        // The library knows what opens each server. The copy holds what this Mac would have made there.
        AccountsBoard(host: host, own: .token(library?[host.session.id]?.saved.token.id ?? ThisMac.current.rootToken))
    }
}

nonisolated extension ThisMac {
    /// `root@pam!trame-macbook-pro-7c1e`
    var rootToken: String { "\(UserID.root)!\(tokenName(for: .root))" }
}

private struct AccountsBoard: View {
    let host: Host
    @State private var desk: AccountsDesk
    @Environment(\.appearsActive) private var isInFront

    init(host: Host, own: AccessHolder) {
        self.host = host
        _desk = State(initialValue: AccountsDesk(host.session, own: own))
    }

    var body: some View {
        HostFrame(section: .accounts, host: host, isAboutOne: false, state: desk.work.map { ("\($0)…", Theme.accent) }) {
            if desk.accounts.value != nil {
                Button { desk.sheet = .account(AccountDraft()) } label: { Label("Nouveau compte", systemImage: "plus") }.buttonStyle(.primary)
            }
        } blocks: {
            if let refusal = desk.refusal {
                RefusalNotice(reason: refusal.reason, correct: refusal.sheet.map { sheet in { (desk.sheet, desk.refusal) = (sheet, nil) } }) { desk.refusal = nil }
            }
            switch desk.accounts {
            case .pending: Color.clear.frame(height: 1)
            // Not being allowed to see who has an account is not the same as nobody having one.
            case .failed(let reason): FailedReading(title: "Comptes", reason: reason) { await desk.load() }
            case .ready(let accounts):
                PeopleBlock(desk: desk, accounts: accounts, machines: host.snapshot.machines)
                GrantsBlock(desk: desk, accounts: accounts, machines: host.snapshot.machines)
                GroupsBlock(desk: desk, accounts: accounts)
                PoolsBlock(desk: desk, snapshot: host.snapshot)
                FactorsBlock(desk: desk)
                AdvancedFold {
                    VStack(alignment: .leading, spacing: Spacing.block) {
                        RealmsBlock(desk: desk, accounts: accounts)
                        RolesBlock(desk: desk, accounts: accounts)
                    }
                }
            }
        }
        .sheet(item: $desk.sheet) { AccountsSheetView(host: host, desk: desk, sheet: $0) }
        // Again when the window comes back in front: somebody may have been added from the browser.
        .task(id: isInFront) { await desk.load() }
    }
}
