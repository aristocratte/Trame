import Testing
@testable import ProxmoxKit

struct RealmTests {
    private static let home = #"{"type":"ldap","server1":"ldap.example.com","base_dn":"dc=example,dc=com","user_attr":"uid","secure":1,"bind_dn":"cn=lecture","filter":"(uid=*)","sync-defaults-options":"scope=users,enable-new=0,remove-vanished=acl;entry","sync_attributes":"email=mail,firstname=givenName","digest":"abc"}"#

    private func realms() async throws -> (StubServer, [RealmDefinition]) {
        let server = try StubServer([
            "GET /access/domains": [.data(#"[{"realm":"maison","type":"ldap"},{"realm":"pve","type":"pve"},{"realm":"pam","type":"pam","default":1}]"#)],
            "GET /access/domains/pam": [.data(#"{"type":"pam","default":1,"digest":"abc"}"#)], "GET /access/domains/pve": [.data(#"{"type":"pve","digest":"abc"}"#)],
            "GET /access/domains/maison": [.data(Self.home)], "PUT /access/domains/maison": [.data("null")],
        ])
        return (server, try await server.client.realms())
    }

    @Test func `the usual two come first, and a directory says how it is read`() async throws {
        let (_, realms) = try await realms()
        #expect(realms.map(\.id) == ["pam", "pve", "maison"])
        #expect(realms.map(\.isDefault) == [true, false, false])
        let home = realms[2]
        #expect(home.encryption == .tls && home.sync.scope == .users && !home.sync.enablesNew && home.sync.removals == [.acl, .entry])
        #expect(home.sync.attributes["email"] == "mail")
    }

    @Test func `what was emptied is deleted, and what is not known here stays`() async throws {
        let (server, realms) = try await realms()
        var new = realms[2]
        (new.reader, new.sync.userFilter, new.server) = ("", "", "annuaire.example.com")
        try await server.client.change(realms[2], to: new, secret: "", isTried: true)
        let body = try #require(server.requests.last?.body)
        #expect(body.contains("server1=annuaire.example.com") && body.contains("mode=ldaps") && body.contains("check-connection=1"))
        #expect(body.hasSuffix("delete=bind_dn%2Cfilter&digest=abc"))
        #expect(!body.contains("password") && !body.contains("secure"))
    }

    @Test func `a sign-in page is added with its secret and its claim`() async throws {
        let server = try StubServer("POST /access/domains", .data("null"))
        var realm = RealmDefinition("compte", .openid)
        (realm.issuer, realm.clientID, realm.nameClaim, realm.createsAccounts) = ("https://id.example.com", "proxmox", "email", true)
        try await server.client.add(realm, secret: "s3cret", isTried: true)
        #expect(server.requests.first?.body == "realm=compte&type=openid&autocreate=1&client-id=proxmox&issuer-url=https%3A%2F%2Fid.example.com&client-key=s3cret&username-claim=email")
    }

    @Test func `a trial says who would come and who would go`() async throws {
        let server = try StubServer("POST /access/domains/maison/sync", .data(#""UPID:pve:0029A489:0F29D5D6:6B308956:auth-realm-sync-test:maison:root@pam:""#))
        _ = try await server.client.synchronise("maison", RealmSync(), isTrial: true)
        #expect(server.requests.first?.body == "scope=both&enable-new=1&remove-vanished=none&dry-run=1")
        let report = RealmSyncReport(log: [
            "(dry test run) starting sync for realm maison", "got data from server, updating users and groups", "syncing users (remove-vanished opts: acl;entry)", "deleting outdated existing users first",
            "remove user 'paul@maison'", "purge users 'paul@maison' ACL entries", "adding user 'camille@maison'", "updating user 'zoe@maison'", "syncing groups", "adding group 'famille-maison'", "TASK OK",
        ])
        #expect(report.added == [.user("camille@maison"), .group("famille-maison")])
        #expect(report.updated == [.user("zoe@maison")] && report.removed == [.user("paul@maison")])
    }
}
