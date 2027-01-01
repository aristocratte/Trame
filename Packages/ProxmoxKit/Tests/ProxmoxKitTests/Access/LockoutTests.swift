import Foundation
import Testing
@testable import ProxmoxKit

struct LockoutTests {
    private static let own = AccessHolder.token("root@pam!trame")
    private static let now = Date(timeIntervalSince1970: 1_798_700_000)
    private static let camille = UserID(name: "camille", realm: "pve")
    private static let administrator = AccessRole(name: "Administrator", privileges: ["Permissions.Modify", "VM.Audit"], isBuiltIn: true)
    private static let chief = AccessRole(name: "Chef", privileges: ["Permissions.Modify"])

    private static func root(_ change: (inout Account) -> Void = { _ in }) -> Account {
        var root = Account(.root)
        root.tokens = [AccountToken("trame", isUnrestricted: true)]
        change(&root)
        return root
    }

    private static func grant(_ holder: AccessHolder, _ role: String = "Administrator", on path: String = "/") -> AccessGrant { AccessGrant(path: path, holder: holder, role: role, reachesBelow: true) }

    private static func accounts(root: Account = root(), _ change: (inout Account) -> Void = { _ in }, grants: [AccessGrant] = []) -> Accounts {
        var user = Account(camille)
        change(&user)
        return Accounts(users: [root, user], groups: [AccountGroup("chefs")], roles: [administrator, chief, AccessRole(name: "NoAccess", privileges: [], isBuiltIn: true)], grants: grants)
    }

    @Test(arguments: [
        (.removeToken("trame", of: .root), .ownToken),
        (.updateToken({ var token = AccountToken("trame", isUnrestricted: true); token.end = now + 3600; return token }(), of: .root), .ownToken),
        // It would keep nothing: nothing was granted to it.
        (.updateToken(AccountToken("trame", isUnrestricted: false), of: .root), .ownRights),
        (.update(root { $0.isOn = false }), .ownAccount),
        (.update(root { $0.end = now + 3600 }), .ownAccount),
        (.remove(.root), .root),
        (.update(root { $0.comment = "Le serveur" }), nil),
        (.remove(camille), nil),
        (.updateToken({ var token = AccountToken("trame", isUnrestricted: true); token.comment = "Trame"; return token }(), of: .root), nil),
    ] as [(AccountsChange, Lockout?)])
    func `the app does not cut itself off`(change: AccountsChange, lockout: Lockout?) {
        #expect(Self.accounts().lockout(by: [change], entering: Self.own, now: Self.now) == lockout)
    }

    @Test func `the last one who can change everything stays, however he can`() {
        let off = Self.root { $0.isOn = false }
        let byGroup = Self.accounts(root: off, { $0.groups = ["chefs"] }, grants: [Self.grant(.group("chefs"), "Chef")])
        for change in [.revoke(byGroup.grants[0]), .removeGroup("chefs"), .removeRole("Chef"), .updateRole(AccessRole(name: "Chef", privileges: ["VM.Audit"])), .update(Account(Self.camille)), .remove(Self.camille)] as [AccountsChange] {
            #expect(byGroup.lockout(by: [change], entering: nil, now: Self.now) == .lastAdministrator)
        }
        // Somebody else can, from now on.
        #expect(byGroup.lockout(by: [.update(Self.root()), .remove(Self.camille)], entering: nil, now: Self.now) == nil)
        #expect(byGroup.lockout(by: [.updateGroup(AccountGroup("chefs", comment: "Tous"))], entering: nil, now: Self.now) == nil)
        // Where nobody could do anything already, nothing is lost.
        #expect(Self.accounts(root: off).lockout(by: [.remove(Self.camille)], entering: nil, now: Self.now) == nil)
    }

    @Test func `an account the app enters for keeps its rights`() {
        let grants = [Self.grant(.user("camille@pve")), Self.grant(.token("camille@pve!trame"))]
        let accounts = Self.accounts({ $0.tokens = [AccountToken("trame", isUnrestricted: false)] }, grants: grants)
        for grant in grants { #expect(accounts.lockout(by: [.revoke(grant)], entering: .token("camille@pve!trame"), now: Self.now) == .ownRights) }
        // The new one is given before the old one is taken back.
        #expect(accounts.lockout(by: [.give(Self.grant(.user("camille@pve"), "Chef")), .revoke(grants[0])], entering: .token("camille@pve!trame"), now: Self.now) == nil)
        #expect(accounts.lockout(by: [.give(Self.grant(.user("camille@pve"), "NoAccess"))], entering: .token("camille@pve!trame"), now: Self.now) == .ownRights)
    }

}
