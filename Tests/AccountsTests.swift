import Foundation
import ProxmoxKit
import Testing
@testable import Trame

struct AccountsTests {
    private let session = ServerSession(name: "aris", link: RecordedLink(pace: 0))
    private var link: any AccountsLink { session.link.parts.accounts }
    private static let own = AccessHolder.token(ThisMac.current.rootToken)
    private static let camille = UserID(name: "camille", realm: "pve")

    private func desk() async -> AccountsDesk {
        let desk = AccountsDesk(session, own: Self.own)
        await desk.load()
        return desk
    }

    private func settled(_ desk: AccountsDesk, until isDone: (AccountsDesk) -> Bool) async throws {
        for _ in 0..<200 where !isDone(desk) { try await Task.sleep(for: .milliseconds(10)) }
        #expect(isDone(desk))
    }

    // What is said

    private static let roles = ProxmoxCatalog.roles + [AccessRole(name: "Sauvegardes", privileges: ["VM.Audit", "VM.Backup", "Datastore.Audit", "Datastore.AllocateSpace"])]

    @Test(arguments: [
        ("PVEVMUser", "/", "Utiliser les machines"), ("PVEVMUser", "/vms", "Utiliser"), ("PVEDatastoreAdmin", "/storage/local", "Administrer"), ("PVEAuditor", "/", "Voir"),
        ("Administrator", "/", "Tout contrôler"), ("Sauvegardes", "/pool/lab", "Utiliser"), ("NoAccess", "/vms", "Aucun accès"),
    ])
    func `a role is said by what it allows where it is given`(name: String, path: String, title: String) throws {
        #expect(RoleMeaning(try #require(Self.roles.first { $0.name == name }), among: Self.roles, at: AccessPlace(path)).title == title)
    }

    /// Proxmox 9 lets an auditor ask the agent of a machine too.
    @Test func `asking the agent is one more way to see`() {
        let auditor = AccessRole(name: "PVEAuditor", privileges: ["VM.Audit", "VM.GuestAgent.Audit"])
        #expect(RoleMeaning(auditor, among: Self.roles + [auditor], at: AccessPlace("/vms")).title == "Voir")
    }

    @Test func `what a role allows on several things is said once for each verb`() throws {
        func detail(_ name: String) throws -> String { RoleMeaning(try #require(Self.roles.first { $0.name == name }), among: Self.roles, at: .server).detail }
        #expect(try detail("Sauvegardes") == "Utiliser les machines et les stockages")
        #expect(try detail("PVEAuditor") == "Tout, sans rien changer")
        #expect(try detail("PVEAdmin").hasPrefix("Administrer les machines, les stockages, les comptes"))
    }

    @Test func `a place is said by its name, and a machine keeps its own`() {
        let machines = [Machine.sample(id: 109)]
        let titles = ["/", "/vms", "/vms/109", "/vms/999", "/storage/local", "/sdn/zones/lab"].map { AccessPlace($0).title(among: machines) }
        #expect(titles == ["Tout le serveur", "Toutes les machines", machines[0].name, "Machine 999", "Stockage local", "/sdn/zones/lab"])
        #expect(AccessPlace("/pool/lab").origin() == "donné sur le pool lab")
    }

    @Test func `somebody is summed up by the most he can, and where`() async throws {
        var accounts = try await link.accounts()
        #expect(accounts.summary(of: .administrator, among: [], in: []) == .administrator)
        // Nothing is written for root, and his token can do as much as he can.
        #expect(accounts.summary(of: Self.own, among: [], in: []) == AccessSummary(title: "Tout contrôler", detail: "Tout le serveur", share: 1))
        #expect(accounts.summary(of: .user("essai@pve"), among: [], in: []) == AccessSummary(title: "Aucun accès", share: 0))
        for (path, holder, role) in [("/vms/100", AccessHolder.user("essai@pve"), "PVEVMUser"), ("/vms/110", .user("essai@pve"), "PVEVMUser"), ("/storage", .group("essais"), "PVEAuditor")] {
            accounts = accounts.applying(.give(AccessGrant(path: path, holder: holder, role: role, reachesBelow: true)))
        }
        let summary = accounts.summary(of: .user("essai@pve"), among: [], in: [])
        #expect(summary.title == "Utiliser" && summary.detail == "Machine 100, Machine 110   et 1 autre accès")
    }

    @Test func `a token is summed up by what it really gets`() async throws {
        let token = AccessHolder.token("essai@pve!application")
        let given = try await link.accounts().applying(.give(AccessGrant(path: "/", holder: token, role: "Administrator", reachesBelow: true)))
        #expect(given.summary(of: token, among: [], in: []) == AccessSummary(title: "Aucun accès", share: 0))
        #expect(given.limit(of: token, in: []) == "Sans effet\u{00A0}: essai@pve n’a pas cet accès lui-même")
        let useful = given.applying(.give(AccessGrant(path: "/vms", holder: .user("essai@pve"), role: "PVEVMUser", reachesBelow: true)))
        #expect(useful.summary(of: token, among: [], in: []) == useful.summary(of: .user("essai@pve"), among: [], in: []))
        #expect(useful.limit(of: token, in: []) == "Limité par essai@pve, qui n’a pas tout cela")
        #expect(useful.limit(of: .user("essai@pve"), in: []) == nil && useful.limit(of: .token("assistant@pve!principal"), in: []) == nil)
    }

    // What is typed

    @Test func `somebody new is given what was chosen, where it was chosen`() {
        var access = FirstAccess()
        #expect(!access.isChosen)
        access.level = .use
        #expect(access.grants(to: .user("camille@pve")).map(\.path) == ["/vms"])
        access.machines = []
        #expect(!access.isChosen)
        access.machines = [110, 100]
        #expect(access.grants(to: .user("camille@pve")).map(\.path) == ["/vms/100", "/vms/110"])
        // The machines chosen before do not hold back who may do everything.
        access.level = .everything
        #expect(access.isChosen && access.grants(to: .user("camille@pve")).map(\.path) == ["/"])
    }

    @Test func `a password is only sent where Proxmox keeps it`() async throws {
        let accounts = try await link.accounts()
        var draft = AccountDraft()
        (draft.account.id, draft.password, draft.access.level) = (Self.camille, "court", FirstAccess.Level.none)
        #expect(!draft.isReady(among: accounts))
        draft.password = "un mot de passe"
        #expect(draft.isReady(among: accounts) && draft.changes == [.add(draft.account, NewPassword("un mot de passe"))])
        draft.account.id = UserID(name: "camille", realm: "pam")
        #expect(draft.isReady(among: accounts) && draft.changes == [.add(draft.account, nil)])
        draft.account.id = UserID(name: "essai", realm: "pve")
        #expect(draft.check(among: accounts) == .wrong("Ce compte existe déjà"))
    }

    @Test func `an access that moves is given there before it is taken back here`() {
        let old = AccessGrant(path: "/vms", holder: .user("essai@pve"), role: "PVEVMUser", reachesBelow: true)
        var draft = GrantDraft(old)
        #expect(draft.changes.isEmpty)
        draft.place = .machine(110)
        let new = AccessGrant(path: "/vms/110", holder: old.holder, role: old.role, reachesBelow: true)
        #expect(draft.changes == [.give(new), .revoke(old)])
        // The same place and the same role: Proxmox writes over it.
        (draft.place, draft.reachesBelow) = (.machines, false)
        #expect(draft.changes.count == 1)
    }

    @Test(arguments: [("a", false), ("1maison", false), ("maison", true), ("pve", false), ("ma maison", false)])
    func `the name of a realm is one that Proxmox takes`(name: String, isGood: Bool) async throws {
        var draft = RealmDraft(new: .ldap)
        draft.realm.id = name
        #expect((draft.check(among: try await link.realms()) == .valid) == isGood)
    }

    // What is done

    @Test func `the app does not cut itself off`() async throws {
        let desk = await desk()
        let accounts = try #require(desk.accounts.value)
        let root = try #require(accounts[.root])
        let own = try #require(root.tokens.first { $0.holder(of: .root) == Self.own })
        #expect(desk.obstacle(to: [.removeToken(own.id, of: .root)]) == "Trame s’en sert")
        #expect(desk.obstacle(to: [.remove(.root)]) == "Proxmox ne va pas sans lui")
        // Even asked for, it is not sent.
        desk.send([.removeToken(own.id, of: .root)])
        desk.turn(own, of: .root, on: false)
        desk.renew(own, of: .root)
        try await Task.sleep(for: .milliseconds(50))
        #expect(try await link.accounts() == accounts && desk.sheet == nil)
    }

    @Test func `the secret of a token is shown once, and what it may do is given with it`() async throws {
        let desk = await desk()
        var draft = TokenDraft(for: UserID(name: "essai", realm: "pve"))
        (draft.token.name, draft.access.level) = ("sauvegarde", .see)
        desk.create(draft)
        try await settled(desk) { $0.sheet != nil }
        guard case .secret(let token, let lost)? = desk.sheet else {
            Issue.record("the secret is not on show")
            return
        }
        #expect(token.id == "essai@pve!sauvegarde" && lost.isEmpty)
        #expect(!String(describing: desk.sheet).contains(token.secret))
        try await settled(desk) { $0.accounts.value?.grants.contains(AccessGrant(path: "/", holder: .token(token.id), role: "PVEAuditor", reachesBelow: true)) == true }
        // Again, with the same name: refused, and nothing typed is lost.
        desk.sheet = nil
        desk.create(draft)
        try await settled(desk) { $0.refusal != nil }
        guard case .token(let kept)? = desk.refusal?.sheet else {
            Issue.record("nothing to correct")
            return
        }
        #expect(kept == draft)
    }

    @Test func `a token turned off finds its end again`() async throws {
        let desk = await desk()
        let user = UserID(name: "essai", realm: "pve")
        var token = try #require(desk.accounts.value?[user]?.tokens.first)
        token.end = .now + 86_400
        desk.send([.updateToken(token, of: user)])
        desk.turn(token, of: user, on: false)
        let off = try #require(desk.accounts.value?[user]?.tokens.first)
        #expect(off.end.map { $0 <= .now } == true)
        desk.turn(off, of: user, on: true)
        #expect(desk.accounts.value?[user]?.tokens.first?.end == token.end)
    }

    @Test func `an account that is turned on enters, even after its end`() {
        var account = Account(Self.camille)
        (account.isOn, account.end) = (true, .now - 10)
        #expect(!account.enters && account.turned(on: true).enters)
        account.end = .now + 86_400
        #expect(account.turned(on: true).end == account.end && !account.turned(on: false).enters)
    }

    @Test func `on the whole server, the roles that are seldom meant stand back`() {
        let offered = Self.roles.useful(at: .server)
        #expect(offered.main.map(\.name) == ["PVETemplateUser", "Sauvegardes", "PVEAuditor", "PVEVMUser", "PVEVMAdmin", "PVEAdmin", "Administrator", "NoAccess"])
        #expect(offered.others.contains { $0.name == "PVEPoolUser" })
    }

    @Test func `once a part is done, the whole is not offered again`() async throws {
        let desk = await desk()
        let account = Account(Self.camille)
        desk.send([.add(account), .give(AccessGrant(path: "/", holder: account.holder, role: "Inconnu", reachesBelow: true))], from: .account(AccountDraft()))
        try await settled(desk) { $0.refusal != nil }
        #expect(desk.refusal?.reason == "role 'Inconnu' does not exist" && desk.refusal?.sheet == nil)
        #expect(try await link.accounts()[Self.camille] != nil)
        desk.send([.add(account)], from: .account(AccountDraft()))
        try await settled(desk) { $0.refusal?.sheet != nil }
    }

    @Test func `the members of a group change by what differs`() async throws {
        let accounts = try await link.accounts()
        var draft = GroupDraft(accounts.groups[0], members: ["essai@pve"])
        #expect(draft.changes(in: accounts).isEmpty)
        draft.members = ["assistant@pve"]
        let changes = draft.changes(in: accounts)
        let after = changes.reduce(accounts) { $0.applying($1) }
        #expect(changes.count == 2)
        #expect(after.members(of: "essais").map(\.id.name) == ["assistant"])
    }

    @Test func `a directory brings its people, and a trial brings nobody`() async throws {
        let desk = await desk()
        var realm = RealmDefinition("maison", .ldap)
        (realm.server, realm.base, realm.nameAttribute) = ("annuaire", "dc=example,dc=com", "uid")
        let unknown = realm
        await #expect(throws: ProxmoxError.self) { try await link.add(unknown, secret: "", isTried: true) }
        realm.server = "ldap.example.com"
        try await link.add(realm, secret: "", isTried: true)
        let before = try await link.accounts()
        #expect(try await desk.report(of: "maison", realm.sync, isTrial: true).added.map(\.name) == ["camille@maison", "zoe@maison", "famille-maison"])
        #expect(try await link.accounts() == before)
        _ = try await desk.report(of: "maison", realm.sync, isTrial: false)
        #expect(try await link.accounts().users.count == before.users.count + 2)
        #expect(try await desk.report(of: "maison", realm.sync, isTrial: true).added.isEmpty)
    }
}
