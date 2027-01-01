import ProxmoxKit
import SwiftUI

/// What can be open over the page of the accounts. Each holds what was typed in it, to be opened again when Proxmox refuses it.
enum AccountsSheet: Identifiable {
    case account(AccountDraft)
    case password(UserID)
    case token(TokenDraft)
    /// The only place where a secret is ever kept: it goes with the sheet.
    case secret(APIToken, lost: [AccessGrant])
    case grant(GrantDraft)
    case group(GroupDraft)
    case pool(PoolDraft)
    case role(RoleDraft)
    case realm(RealmDraft)
    case sync(RealmDefinition)
    case factor(FactorDraft)
    case recovery([String], of: UserID)
    case loss(Loss)

    /// Something that cannot be undone, for which a name is typed.
    struct Loss {
        let title: String
        let consequence: String
        let name: String
        let confirmation: String
        let perform: () -> Void
    }

    var id: String {
        switch self {
        case .account(let draft): "account \(draft.origin?.id.description ?? "")"
        case .password(let user): "password \(user)"
        case .token(let draft): "token \(draft.user) \(draft.origin?.id ?? "")"
        case .secret(let token, _): "secret \(token.id)"
        case .grant(let draft): "grant \(draft.origin?.id ?? "")"
        case .group(let draft): "group \(draft.origin?.id ?? "")"
        case .pool(let draft): "pool \(draft.origin?.id ?? "")"
        case .role(let draft): "role \(draft.origin?.id ?? "")"
        case .realm(let draft): "realm \(draft.origin?.id ?? "")"
        case .sync(let realm): "sync \(realm.id)"
        case .factor: "factor"
        case .recovery(_, let user): "recovery \(user)"
        case .loss(let loss): "loss \(loss.title)"
        }
    }
}

struct AccountsSheetView: View {
    let host: Host
    let desk: AccountsDesk
    let sheet: AccountsSheet

    private var machines: [Machine] { host.snapshot.machines }

    var body: some View {
        if let accounts = desk.accounts.value {
            switch sheet {
            case .account(let draft): AccountSheet(desk: desk, accounts: accounts, machines: machines, draft: draft)
            case .password(let user): PasswordSheet(desk: desk, user: user)
            case .token(let draft): TokenSheet(desk: desk, accounts: accounts, machines: machines, draft: draft)
            case .secret(let token, let lost): SecretSheet(token: token, lost: lost.map { $0.place.title(among: machines) })
            case .grant(let draft): GrantSheet(desk: desk, accounts: accounts, snapshot: host.snapshot, draft: draft)
            case .group(let draft): GroupSheet(desk: desk, accounts: accounts, draft: draft)
            case .pool(let draft): PoolSheet(desk: desk, snapshot: host.snapshot, draft: draft)
            case .role(let draft): RoleSheet(desk: desk, roles: accounts.roles, draft: draft)
            case .realm(let draft): RealmSheet(desk: desk, draft: draft)
            case .sync(let realm): SyncSheet(desk: desk, realm: realm)
            case .factor(let draft): FactorSheet(desk: desk, accounts: accounts, draft: draft)
            case .recovery(let codes, let user): RecoverySheet(codes: codes, user: user)
            case .loss(let loss):
                TypedNameSheet(title: loss.title, symbol: "trash", loss: loss.consequence, name: loss.name, confirmation: loss.confirmation, perform: loss.perform)
            }
        }
    }
}
