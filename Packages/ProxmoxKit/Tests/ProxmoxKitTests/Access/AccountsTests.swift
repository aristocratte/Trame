import Foundation
import Testing
@testable import ProxmoxKit

struct AccountsTests {
    private static let camille = UserID(name: "camille", realm: "pve")

    @Test func `accounts are read with their tokens, their groups and what they were granted`() async throws {
        let server = try StubServer([
            "GET /access/permissions": [.data(#"{"/":{"Permissions.Modify":1}}"#)],
            "GET /access/acl": [.data(#"[{"path":"/vms","type":"group","ugid":"famille","roleid":"PVEVMUser","propagate":1}]"#)],
            "GET /access/users": [.data(#"""
            [{"userid":"root@pam","enable":1,"expire":0,"realm-type":"pam","email":"root@example.com","tokens":[{"tokenid":"trame","privsep":0,"expire":0,"comment":" "}]},
             {"userid":"camille@pve","enable":0,"expire":1798761600,"firstname":"Camille","groups":"famille","tokens":[{"tokenid":"ci","privsep":"1","expire":1798761600}]}]
            """#)],
            "GET /access/groups": [.data(#"[{"groupid":"famille","users":"camille@pve","comment":"À la maison"}]"#)],
            "GET /access/roles": [.data(#"[{"roleid":"PVEVMUser","privs":"VM.Console,VM.Audit","special":1}]"#)],
        ])
        let accounts = try await server.client.accounts()
        #expect(accounts.users.map(\.id) == [.root, Self.camille])
        let camille = try #require(accounts[Self.camille])
        #expect(!camille.isOn && camille.firstName == "Camille" && camille.groups == ["famille"])
        #expect(camille.end == Date(timeIntervalSince1970: 1_798_761_600) && camille.tokens.first?.end == camille.end)
        #expect(camille.tokens.first?.isUnrestricted == false)
        let root = try #require(accounts[.root])
        #expect(root.end == nil && root.tokens == [AccountToken("trame", isUnrestricted: true)])
        #expect(accounts.members(of: "famille").map(\.id) == [Self.camille])
        #expect(accounts.grants(for: camille.holder).map(\.role) == ["PVEVMUser"])
        #expect(accounts.grants(for: .token("camille@pve!ci")).isEmpty)
    }

    private static func account(_ change: (inout Account) -> Void = { _ in }) -> Account {
        var account = Account(camille)
        change(&account)
        return account
    }

    @Test(arguments: [
        (.add(account { ($0.firstName, $0.groups) = ("Camille", ["web", "famille"]) }, NewPassword("un mot de passe")), "POST /access/users",
         "enable=1&expire=0&firstname=Camille&lastname=&email=&comment=&groups=famille%2Cweb&userid=camille%40pve&password=un%20mot%20de%20passe"),
        // What was emptied is sent too: Proxmox would keep it.
        (.update(account { ($0.isOn, $0.end) = (false, Date(timeIntervalSince1970: 1_798_761_600)) }), "PUT /access/users/camille%40pve", "enable=0&expire=1798761600&firstname=&lastname=&email=&comment=&groups="),
        (.remove(camille), "DELETE /access/users/camille%40pve", ""),
        (.updateToken(AccountToken("ci", isUnrestricted: false), of: camille), "PUT /access/users/camille%40pve/token/ci", "privsep=1&expire=0&comment=%20"),
        (.removeToken("ci", of: camille), "DELETE /access/users/camille%40pve/token/ci", ""),
        (.addGroup(AccountGroup("web", comment: "Site")), "POST /access/groups", "groupid=web&comment=Site"),
        (.addRole(AccessRole(name: "Sauvegardes", privileges: ["VM.Audit", "VM.Backup"])), "POST /access/roles", "roleid=Sauvegardes&privs=VM.Audit%2CVM.Backup"),
        (.give(AccessGrant(path: "/storage/local", holder: .group("web"), role: "PVEAuditor", reachesBelow: false)), "PUT /access/acl", "path=%2Fstorage%2Flocal&roles=PVEAuditor&groups=web&propagate=0"),
    ] as [(AccountsChange, String, String)])
    func `each change is one call`(change: AccountsChange, line: String, body: String) async throws {
        let server = try StubServer(line.removingPercentEncoding!, .data("null"))
        try await server.client.change(change)
        #expect(server.requests.map(\.line) == [line])
        #expect(server.requests.first?.body == body)
    }

    @Test func `what was granted goes with whom, or with what, it was about`() {
        var user = Account(Self.camille)
        (user.groups, user.tokens) = (["web"], [AccountToken("ci", isUnrestricted: false)])
        func grant(_ holder: AccessHolder, _ role: String = "lab") -> AccessGrant { AccessGrant(path: "/vms", holder: holder, role: role, reachesBelow: true) }
        let accounts = Accounts(users: [user], groups: [AccountGroup("web")], roles: [AccessRole(name: "lab", privileges: [])], grants: [grant(user.holder), grant(.token("camille@pve!ci")), grant(.group("web"), "PVEAuditor")])
        #expect(accounts.applying(.remove(user.id)).grants.map(\.holder) == [.group("web")])
        #expect(accounts.applying(.removeToken("ci", of: user.id)).grants.count == 2)
        #expect(accounts.applying(.removeRole("lab")).grants.map(\.role) == ["PVEAuditor"])
        let without = accounts.applying(.removeGroup("web"))
        #expect(without.grants.count == 2 && without.users.first?.groups.isEmpty == true)
        // Proxmox writes nothing for him.
        #expect(accounts.applying(.give(grant(.user("root@pam")))) == accounts)
    }
}
