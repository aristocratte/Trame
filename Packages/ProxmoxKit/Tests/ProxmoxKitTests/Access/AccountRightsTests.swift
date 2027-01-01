import Testing
@testable import ProxmoxKit

struct AccountRightsTests {
    private static let camille = AccessHolder.user("camille@pve")
    private static let token = AccessHolder.token("camille@pve!ci")

    private static func grant(_ holder: AccessHolder, _ role: String, on path: String, reachesBelow: Bool = true) -> AccessGrant { AccessGrant(path: path, holder: holder, role: role, reachesBelow: reachesBelow) }

    private static func accounts(isUnrestricted: Bool = false, _ grants: [AccessGrant]) -> Accounts {
        var user = Account(UserID(name: "camille", realm: "pve"))
        (user.groups, user.tokens) = (["famille"], [AccountToken("ci", isUnrestricted: isUnrestricted)])
        let roles = [("Administrator", ["Permissions.Modify", "VM.Audit", "VM.PowerMgmt"]), ("Voir", ["VM.Audit"]), ("Utiliser", ["VM.Audit", "VM.PowerMgmt"]), ("NoAccess", [])].map { AccessRole(name: $0.0, privileges: $0.1) }
        return Accounts(users: [Account(.root), user], groups: [AccountGroup("famille")], roles: roles, grants: grants)
    }

    @Test func `what is nearest replaces what is further up, and a group stands back`() {
        let accounts = Self.accounts([
            Self.grant(.group("famille"), "Administrator", on: "/"), Self.grant(Self.camille, "Voir", on: "/vms"), Self.grant(.group("famille"), "Utiliser", on: "/vms"), Self.grant(Self.camille, "NoAccess", on: "/vms/109"),
        ])
        #expect(accounts.isAdministrator(Self.camille))
        #expect(accounts.privileges(of: Self.camille, at: "/vms") == ["VM.Audit"])
        #expect(accounts.privileges(of: Self.camille, at: "/vms/110") == ["VM.Audit"])
        #expect(accounts.privileges(of: Self.camille, at: "/vms/109").isEmpty)
        #expect(accounts.privileges(of: .user("root@pam"), at: "/vms/109").count == 3)
    }

    @Test func `what stops at a path does not go down`() {
        let accounts = Self.accounts([Self.grant(Self.camille, "Voir", on: "/"), Self.grant(Self.camille, "Utiliser", on: "/vms", reachesBelow: false)])
        #expect(accounts.privileges(of: Self.camille, at: "/vms") == ["VM.Audit", "VM.PowerMgmt"])
        #expect(accounts.privileges(of: Self.camille, at: "/vms/109") == ["VM.Audit"])
        // It does not hide what a group gives further down either.
        let shared = accounts.applying(.give(Self.grant(.group("famille"), "Administrator", on: "/vms")))
        #expect(shared.privileges(of: Self.camille, at: "/vms/109").count == 3 && shared.privileges(of: Self.camille, at: "/vms").count == 2)
    }

    /// Whoever only looks at what a token was given believes it can do more.
    @Test func `a token never does more than its account`() {
        let given = Self.grant(Self.token, "Administrator", on: "/")
        #expect(Self.accounts([given]).privileges(of: Self.token, at: "/vms").isEmpty)
        let accounts = Self.accounts([given, Self.grant(Self.camille, "Utiliser", on: "/vms")])
        #expect(accounts.privileges(of: Self.token, at: "/").isEmpty)
        #expect(accounts.privileges(of: Self.token, at: "/vms/109") == ["VM.Audit", "VM.PowerMgmt"])
        #expect(Self.accounts(isUnrestricted: true, [Self.grant(Self.camille, "Voir", on: "/")]).privileges(of: Self.token, at: "/") == ["VM.Audit"])
        #expect(Self.accounts([Self.grant(Self.camille, "Voir", on: "/")]).privileges(of: Self.token, at: "/").isEmpty)
    }

    @Test func `a pool adds up, and takes everything away when it says so`() {
        var pool = ResourcePool("lab")
        (pool.machines, pool.storages) = ([109], ["local"])
        let machine = Self.grant(Self.camille, "Voir", on: "/vms/109")
        #expect(Self.accounts([machine, Self.grant(.group("famille"), "Utiliser", on: "/pool")]).privileges(of: Self.camille, at: "/vms/109", in: [pool]) == ["VM.Audit", "VM.PowerMgmt"])
        #expect(Self.accounts([machine, Self.grant(.group("famille"), "NoAccess", on: "/pool/lab")]).privileges(of: Self.camille, at: "/vms/109", in: [pool]).isEmpty)
        #expect(Self.accounts([Self.grant(Self.camille, "Voir", on: "/pool/lab")]).privileges(of: Self.camille, at: "/vms/110", in: [pool]).isEmpty)
    }
}
