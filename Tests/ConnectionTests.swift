import Foundation
import Synchronization
import Testing
@testable import ProxmoxKit
@testable import Trame

/// One form, what may be asked after it, and what every answer leads to.
@Suite(.timeLimit(.minutes(1)))
struct ConnectionFlowTests {
    private let server = FakeProxmox()
    private let bench: Bench
    private let flow: ConnectionFlow

    init() {
        bench = Bench(server)
        flow = ConnectionFlow(library: bench.library)
    }

    /// Fills the form and presses its button.
    private func send(to address: String? = nil, _ password: String = FakeProxmox.password, with flow: ConnectionFlow? = nil) async {
        let flow = flow ?? self.flow
        if let address { flow.address = address }
        flow.password.text = password
        flow.proceed()
        await flow.settle()
    }

    /// Says yes to the certificate on show.
    private func trust(with flow: ConnectionFlow? = nil) async {
        let flow = flow ?? self.flow
        flow.trustCertificate()
        await flow.settle()
    }

    private func connect() async {
        await send(to: "192.168.1.125")
        await trust()
    }

    @Test func `one form and one yes make a server of the list`() async throws {
        await send(to: "https://192.168.1.125:8006/#v1")
        guard case .certificate(let question, _) = flow.step else { return wrongStep() }
        #expect(question.reason == .unknown)
        #expect(question.certificate == .first)

        // Nothing is typed again.
        await trust()
        let saved = try #require(bench.library.servers.first?.saved)
        #expect(flow.step.server == saved.id)
        #expect(saved.name == "aris")
        #expect(saved.address.displayName == "192.168.1.125")
        #expect(saved.trust == .pinned(PresentedCertificate.first.fingerprint))
        #expect(saved.token == .init(id: "root@pam!trame-mac-d-aris-7c1e", isOwn: true))
        #expect(bench.vault.secrets[saved.id] == server.tokens[saved.token.id])
        #expect(bench.library.sessions.map(\.id) == [saved.id])
        #expect(bench.shelf.read() == [saved])
    }

    @Test func `nothing secret leaves before somebody has accepted the certificate, and the Return key does not`() async {
        await send(to: "192.168.1.125")
        flow.proceed()
        await flow.settle()
        guard case .certificate = flow.step else { return wrongStep() }
        #expect(server.requests == ["probe 192.168.1.125"])
        #expect(server.passwords.isEmpty)
    }

    @Test func `a certificate the Mac vouches for raises no question`() async {
        server.show(.vouchedFor)
        await send(to: "pve.maison.lan")
        #expect(flow.step.server != nil)
        #expect(bench.library.servers.first?.saved.trust == .system)
    }

    @Test func `the form says which field comes next`() {
        #expect(flow.missing == .address && !flow.isReady)
        flow.address = "192.168.1.125"
        #expect(flow.missing == .password)
        flow.user = " "
        #expect(flow.missing == .user)
        flow.way = .token
        #expect(flow.missing == .tokenID)
        flow.tokenID = "root@pam!maison"
        #expect(flow.missing == .tokenSecret)
        flow.tokenSecret.text = "33333333-3333-4333-8333-333333333333"
        #expect(flow.missing == nil && flow.isReady)
    }

    @Test func `the password is forgotten as soon as it has served`() async {
        server.wantsCode()
        await connect()
        guard case .code = flow.step else { return wrongStep() }
        #expect(flow.password.isEmpty)
    }

    @Test func `a wrong password is asked again, and nothing else is`() async {
        await send(to: "192.168.1.125", "faux")
        await trust()
        guard case .form = flow.step else { return wrongStep() }
        #expect(flow.progress == .refused(.password, "Compte ou mot de passe refusé."))
        #expect(flow.missing == .password)
        #expect((flow.address, flow.user) == ("192.168.1.125", "root"))

        await send()
        #expect(flow.step.server != nil)
        #expect(server.requests == ["probe 192.168.1.125"])
    }

    @Test func `the certificate that was accepted is only good for its address`() async {
        await send(to: "192.168.1.125", "faux")
        await trust()
        #expect(flow.recognised != nil)
        await send(to: "10.0.0.2")
        #expect(flow.recognised == nil)
        guard case .certificate = flow.step else { return wrongStep() }
        #expect(server.passwords == ["faux"])
    }

    @Test func `what was said about a field goes when it is corrected, not when it gets the focus`() async {
        await send(to: "192.168.1.125", "faux")
        await trust()
        let refusal = flow.progress
        // A field writes what it holds when somebody enters it.
        (flow.password, flow.user, flow.address) = (Secret(), "root", "192.168.1.125")
        #expect(flow.progress == refusal)
        flow.user = "jean"
        #expect(flow.progress == .idle)
    }

    @Test func `a code that is refused is asked again`() async {
        server.wantsCode()
        await connect()
        flow.code = "000 000"
        flow.proceed()
        await flow.settle()
        guard case .code = flow.step else { return wrongStep() }
        #expect(flow.progress == .failed("Code refusé."))
        #expect(flow.code.isEmpty)

        // The way authenticator apps show it.
        flow.code = "123 456"
        flow.proceed()
        await flow.settle()
        #expect(flow.step.server != nil)
        #expect(server.tokens.count == 1)
    }

    @Test func `a code has six digits`() async {
        server.wantsCode()
        await connect()
        for unfinished in ["", "12345", "1234567", "12345a"] {
            flow.code = unfinished
            #expect(!flow.isReady)
        }
        flow.code = "123456"
        #expect(flow.isReady)
    }

    @Test func `a server that does not answer can be tried again, with nothing to type`() async {
        server.answerProbes(with: .unreachable("timed out"))
        flow.address = "192.168.1.125"
        flow.password.text = FakeProxmox.password
        flow.proceed()
        #expect(flow.isWorking)
        await flow.settle()
        #expect(flow.progress == .silent(.home, "Le serveur ne répond pas. timed out"))

        server.answerProbes(with: nil)
        flow.proceed()
        await flow.settle()
        await trust()
        #expect(flow.step.server != nil)
    }

    @Test func `the first attempt goes on by itself once macOS allows the local network`() async {
        server.holdBack()
        flow.address = "192.168.1.125"
        flow.password.text = FakeProxmox.password
        flow.proceed()
        while flow.progress != .heldBack { await Task.yield() }
        #expect(flow.isWorking)
        server.letThrough()
        await flow.settle()
        guard case .certificate = flow.step else { return wrongStep() }
    }

    /// Away from home, one would rather give the address of Tailscale than wait.
    @Test func `another address can be typed while macOS is still asking about the first`() async {
        server.holdBack()
        flow.address = "192.168.1.125"
        flow.password.text = FakeProxmox.password
        flow.proceed()
        while flow.progress != .heldBack { await Task.yield() }
        flow.address = "100.101.7.20"
        #expect(flow.progress == .idle)
        server.letThrough()
        await flow.settle()
        guard case .form = flow.step else { return wrongStep() }

        flow.proceed()
        await flow.settle()
        guard case .certificate(_, let found) = flow.step else { return wrongStep() }
        #expect(found.address.displayName == "100.101.7.20")
    }

    @Test func `something else than a Proxmox answers`() async {
        server.answerProbes(with: .notProxmox)
        await send(to: "192.168.1.1")
        #expect(flow.progress == .stranger("Cette adresse n’est pas un serveur Proxmox VE."))
        #expect(flow.progress.entry == .address)
    }

    @Test(arguments: ["192.168.1", "pve maison", "https://", "pve.lan:99999"])
    func `what is not an address is not tried`(typed: String) async {
        await send(to: typed)
        #expect(flow.progress.entry == .address)
        #expect(server.requests.isEmpty)
    }

    @Test func `neither is an account or a token that makes no sense`() async {
        flow.user = "ro ot"
        await send(to: "192.168.1.125")
        #expect(flow.progress.entry == .user)
        flow.way = .token
        (flow.tokenID, flow.tokenSecret.text) = ("maison", "33333333-3333-4333-8333-333333333333")
        flow.proceed()
        #expect(flow.progress.entry == .tokenID)
        (flow.tokenID, flow.tokenSecret.text) = ("root@pam!maison", "33333333")
        flow.proceed()
        #expect(flow.progress.entry == .tokenSecret)
        #expect(server.requests.isEmpty)
    }

    @Test func `the realms of the server take the place of the usual two`() async {
        server.offer([.init(id: "pam", title: "Linux PAM standard authentication"), .init(id: "annuaire", title: "Annuaire de Paris")])
        #expect(flow.realms.map(\.id) == ["pam", "pve"])
        (flow.user, flow.realm) = ("jean", "pve")
        server.accept("jean@pam")
        await send(to: "192.168.1.125")
        // The same name in another realm is somebody else: it is for the person to say.
        #expect(flow.progress == .refused(.user, "Ce serveur n’a pas le royaume «\u{00A0}pve\u{00A0}»."))
        #expect(flow.realms.map(\.name) == ["Linux PAM", "Annuaire de Paris"])
        #expect(flow.realm == "pam")
        #expect(server.passwords.isEmpty)
    }

    @Test func `a certificate that changes on the way stops everything before the password leaves`() async throws {
        await send(to: "192.168.1.125")
        server.show(.second)
        await trust()

        guard case .certificate(let question, _) = flow.step else { return wrongStep() }
        #expect(question.reason == .replaced(PresentedCertificate.first.fingerprint))
        #expect(question.certificate == .second)
        #expect(server.passwords.isEmpty)
        #expect(bench.library.servers.isEmpty)

        // Even accepted, it gets nothing that was typed for the other one.
        #expect(flow.password.isEmpty)
        await trust()
        guard case .form = flow.step else { return wrongStep() }
        #expect(server.passwords.isEmpty)
        await send()
        #expect(bench.library.servers.first?.saved.trust == .pinned(PresentedCertificate.second.fingerprint))
    }

    @Test func `going back keeps what was typed, except what has served`() async {
        server.wantsCode()
        server.accept("jean@pve")
        (flow.user, flow.realm) = ("jean", "pve")
        await send(to: "192.168.1.125")
        flow.goBack()
        guard case .form = flow.step else { return wrongStep() }
        #expect(!flow.canGoBack && flow.isReady)

        flow.proceed()
        await flow.settle()
        await trust()
        flow.code = "123"
        flow.goBack()
        #expect((flow.address, flow.user, flow.realm) == ("192.168.1.125", "jean", "pve"))
        #expect(flow.code.isEmpty && flow.missing == .password)
    }

    @Test func `giving up in the middle leaves nothing behind, on the server either`() async {
        await send(to: "192.168.1.125")
        server.holdAnswers()
        flow.trustCertificate()
        flow.giveUp()
        #expect(flow.progress == .idle && flow.isReady)
        flow.password.text = "autre chose"
        server.releaseAnswers()
        await flow.settle()
        while !server.tokens.isEmpty { await Task.yield() }
        #expect(server.passwords.count == 1)
        #expect(bench.library.servers.isEmpty)
        // An answer that comes too late does not touch what is being typed.
        #expect(flow.password.text == "autre chose")
        guard case .form = flow.step else { return wrongStep() }
    }

    @Test func `the token this Mac had is replaced, the one of another Mac is left alone`() async throws {
        server.give("root@pam!trame-mac-d-aris-7c1e", secret: "11111111-1111-4111-8111-111111111111")
        server.give("root@pam!trame-mac-d-aris-90ab", secret: "22222222-2222-4222-8222-222222222222")
        await connect()

        let saved = try #require(bench.library.servers.first?.saved)
        #expect(server.tokens.count == 2)
        #expect(server.tokens["root@pam!trame-mac-d-aris-90ab"] == "22222222-2222-4222-8222-222222222222")
        #expect(bench.vault.secrets[saved.id] == server.tokens[saved.token.id])
        #expect(server.tokens[saved.token.id] != "11111111-1111-4111-8111-111111111111")
    }

    @Test func `a server that is there already is not added twice`() async throws {
        await connect()
        let known = try #require(bench.library.servers.first?.saved)
        let requests = server.requests.count

        let again = ConnectionFlow(library: bench.library)
        await send(to: " https://192.168.1.125:8006/ ", with: again)
        #expect(again.progress == .known(known, elsewhere: nil))
        #expect(server.requests.count == requests)
        // The same address is the same server: there is nothing to insist on.
        again.goOnAnyway()
        #expect(again.progress == .known(known, elsewhere: nil))
        // Another one is another matter.
        again.address = "10.0.0.2"
        #expect(again.progress == .idle && again.isReady)
    }

    @Test func `the same certificate at another address is most likely the same server, and only the person can tell`() async throws {
        await connect()
        let known = try #require(bench.library.servers.first?.saved)

        let again = ConnectionFlow(library: bench.library)
        await send(to: "pve.maison.lan", with: again)
        guard case .known(known, elsewhere: .some) = again.progress else { return wrongStep() }
        again.goOnAnyway()
        await again.settle()
        guard case .certificate = again.step else { return wrongStep() }
        await trust(with: again)
        #expect(bench.library.names == ["aris", "aris 2"])
    }

    @Test func `a token somebody has is tried before it is kept`() async throws {
        let (id, secret) = ("root@pam!maison", "33333333-3333-4333-8333-333333333333")
        server.give(id, secret: secret)
        (flow.address, flow.way) = ("192.168.1.125", .token)
        (flow.tokenID, flow.tokenSecret.text) = (id, "44444444-4444-4444-8444-444444444444")
        flow.proceed()
        await flow.settle()
        await trust()
        #expect(flow.progress == .refused(.tokenSecret, "Jeton refusé."))
        #expect(bench.library.servers.isEmpty)

        // Pasted whole, as in a script: its secret does not stay where it shows.
        flow.tokenID = "PVEAPIToken=\(id)=\(secret)"
        #expect((flow.tokenID, flow.tokenSecret.text) == (id, secret))
        flow.proceed()
        await flow.settle()
        let saved = try #require(bench.library.servers.first?.saved)
        #expect(saved.token == .init(id: id, isOwn: false))
        #expect(bench.vault.secrets[saved.id] == secret)
        #expect(server.passwords.isEmpty)
    }

    @Test func `a Keychain that refuses is asked again without signing in again`() async throws {
        bench.vault.refuse(.denied)
        await connect()
        guard case .keeping = flow.step else { return wrongStep() }
        #expect(flow.progress == .failed("Le trousseau n’a pas été ouvert à Trame."))
        #expect(bench.library.servers.isEmpty)
        #expect(bench.shelf.read().isEmpty)

        bench.vault.refuse(nil)
        flow.proceed()
        // It may still say yes: the token is not taken away in the meantime.
        #expect(!flow.canGoBack)
        await flow.settle()
        #expect(flow.step.server != nil)
        #expect(server.passwords.count == 1)
    }

    @Test(arguments: [true, false])
    func `a token nobody will use does not stay on the server`(isClosed: Bool) async {
        bench.vault.refuse(.locked)
        await connect()
        #expect(server.tokens.count == 1)
        if isClosed { flow.abandon() } else { flow.goBack() }
        while !server.tokens.isEmpty { await Task.yield() }
        #expect(bench.library.servers.isEmpty)
    }

    @Test func `signing in again only takes the password, and gives the same server a new secret`() async throws {
        await connect()
        try bench.library.rename(flow.step.server ?? "", to: "maison")
        let before = try #require(bench.library.servers.first?.saved)
        let secret = bench.vault.secrets[before.id]

        let again = ConnectionFlow(library: bench.library, renewing: before)
        #expect((again.address, again.user, again.realm) == ("192.168.1.125", "root", "pam"))
        #expect(again.missing == .password)
        // The certificate was accepted before, and it is the same.
        await send(with: again)
        #expect(bench.library.servers.map(\.saved) == [before])
        #expect(bench.vault.secrets[before.id] != secret)
        #expect(bench.vault.secrets[before.id] == server.tokens[before.token.id])
    }

    @Test func `signing in again to a server that has another certificate shows both, and keeps nothing for it`() async throws {
        await connect()
        server.show(.second)
        let again = ConnectionFlow(library: bench.library, renewing: try #require(bench.library.servers.first?.saved))
        await send(with: again)
        guard case .certificate(let question, _) = again.step else { return wrongStep() }
        #expect(question.reason == .replaced(PresentedCertificate.first.fingerprint))
        #expect(again.password.isEmpty)
        #expect(server.passwords.count == 1)
    }

    @Test func `no description says what is secret`() async {
        await send(to: "192.168.1.125", "un-mot-de-passe")
        flow.tokenID = "root@pam!maison=33333333-3333-4333-8333-333333333333"
        var dumped = ""
        dump(flow, to: &dumped)
        #expect(dumped.contains("192.168.1.125") && dumped.contains("root@pam!maison"))
        for text in [dumped, "\(flow.password)", String(reflecting: flow.tokenSecret), "\([flow.password])"] {
            #expect(!text.contains("un-mot-de-passe") && !text.contains("33333333"))
        }
        let key = ServerKey(place: TrustedAddress(address: .home, trust: .system), token: .sample)
        dumped = ""
        dump(key, to: &dumped)
        #expect(!(dumped + "\(key)").contains(APIToken.sample.secret))
    }

    private func wrongStep(_ place: SourceLocation = #_sourceLocation) {
        Issue.record("at \(flow.step), \(flow.progress)", sourceLocation: place)
    }
}

/// The list, from one launch to the next.
@Suite(.timeLimit(.minutes(1)))
struct ServerLibraryTests {
    private let server = FakeProxmox()

    private func saved(_ name: String, at address: String = "192.168.1.125", isOwn: Bool = true) throws -> SavedServer {
        SavedServer(
            id: "id-\(name)", name: name, address: try ServerAddress(parsing: address), trust: .pinned(PresentedCertificate.first.fingerprint),
            token: .init(id: APIToken.sample.id, isOwn: isOwn)
        )
    }

    /// A Mac that has connected these servers before.
    private func bench(_ servers: [SavedServer], secrets: [String: String]? = nil) throws -> Bench {
        server.give(APIToken.sample.id, secret: APIToken.sample.secret)
        return try Bench(server, servers: servers, secrets: secrets ?? Dictionary(uniqueKeysWithValues: servers.map { ($0.id, APIToken.sample.secret) }))
    }

    @Test func `as long as no server is known there is the way in, and the copy for who asks`() async throws {
        let library = Bench(server).library
        #expect(library.isAtDoor)
        #expect(library.ids.isEmpty && library.sessions.isEmpty)
        // Only the password is left to type.
        #expect(library.firstConnection().address == "proxmox-maison")
        #expect(library.firstConnection().missing == .password)

        library.visitCopy()
        #expect(!library.isAtDoor)
        #expect(library.ids == ["copie"] && library.sessions.map(\.id) == ["copie"])
        // From the copy, connecting is going back to the page, with no sheet over it.
        library.connect()
        #expect(library.isAtDoor && library.errand == nil)
    }

    @Test func `once a server is known, the first page and the copy are out of the way`() async throws {
        let library = Bench(server).library
        library.visitCopy()
        try await library.take(saved("a"), with: .sample)
        #expect(!library.isAtDoor && library.ids == ["id-a"])
        library.connect()
        guard case .connect(let flow) = library.errand else { return #expect(Bool(false), "a sheet was asked for") }
        // The copy only knows where the first one was.
        #expect(flow.address.isEmpty)

        _ = try await library.forget(saved("a"))
        #expect(library.isAtDoor)
    }

    @Test func `the servers of the last launch are opened again`() async throws {
        let library = try bench([saved("a"), saved("b", at: "10.0.0.2")]).library
        #expect(!library.isAtDoor && library.ids == ["id-a", "id-b"])
        #expect(library.sessions.isEmpty)
        await library.openAll()
        #expect(library.sessions.map(\.name) == ["a", "b"])
        #expect(library.servers.allSatisfy { $0.closure == nil })
    }

    @Test func `a server whose secret is gone asks to sign in again`() async throws {
        let library = try bench([saved("a"), saved("b", at: "10.0.0.2")], secrets: ["id-b": APIToken.sample.secret]).library
        await library.openAll()
        #expect(library["id-a"]?.closure == .secretGone)
        #expect(library.sessions.map(\.name) == ["b"])
    }

    @Test func `a Keychain that stays shut is asked again, and nothing is lost`() async throws {
        let bench = try bench([saved("a")])
        bench.vault.refuse(.locked)
        await bench.library.openAll()
        #expect(bench.library["id-a"]?.closure == .withheld(.locked))
        bench.vault.refuse(nil)
        await bench.library.open("id-a")
        #expect(bench.library.sessions.count == 1)
    }

    /// Asking again every three seconds with a token the server refuses is how a Mac gets banned.
    @Test func `a server that refuses the token is left alone until somebody signs in again`() async throws {
        let library = try bench([saved("a")], secrets: ["id-a": "55555555-5555-4555-8555-555555555555"]).library
        await library.openAll()
        let session = try #require(library.sessions.first)
        await session.refresh()
        #expect(session.failure == .signInRefused)
        #expect(library["id-a"]?.closure == .tokenRefused)
        #expect(library.sessions.isEmpty)
        #expect(library.ids == ["id-a"])
    }

    /// Tailscale is off, or the server has moved. It is not closed: its pages come back by themselves.
    @Test func `a server out of reach goes on being asked, and signing in again can change its address`() async throws {
        let library = try bench([saved("a")]).library
        server.fallSilent()
        await library.openAll()
        let session = try #require(library.sessions.first)
        await session.refresh()
        guard case .unreachable = session.failure else { return #expect(Bool(false), "it cannot have answered") }
        #expect(library["id-a"]?.closure == nil)
        #expect(library.sessions.first === session)

        library.signInAgain(to: try saved("a"))
        guard case .connect(let flow) = library.errand else { return #expect(Bool(false), "a sheet was asked for") }
        #expect(flow.address == "192.168.1.125" && !flow.isWorking)
    }

    @Test func `a new name is written, and the session goes on`() async throws {
        let bench = try bench([saved("a")])
        await bench.library.openAll()
        let session = try #require(bench.library.sessions.first)
        try bench.library.rename("id-a", to: "maison")
        #expect(bench.library.sessions.first === session)
        #expect(session.name == "maison")
        #expect(bench.shelf.read().map(\.name) == ["maison"])
    }

    @Test func `a certificate that was renewed is accepted for that server only`() async throws {
        let bench = try bench([saved("a"), saved("b", at: "10.0.0.2")])
        await bench.library.openAll()
        try await bench.library.trust(.second, of: "id-a")
        #expect(bench.shelf.read().map(\.trust) == [.pinned(PresentedCertificate.second.fingerprint), .pinned(PresentedCertificate.first.fingerprint)])
        #expect(bench.library.sessions.count == 2)
    }

    @Test func `forgetting takes the secret away, and the token on the server`() async throws {
        let bench = try bench([saved("a")])
        await bench.library.openAll()
        #expect(try await bench.library.forget(saved("a")) == .deleted)
        #expect(bench.vault.secrets.isEmpty)
        #expect(server.tokens.isEmpty)
        #expect(bench.shelf.read().isEmpty)
        #expect(bench.library.isAtDoor)
    }

    @Test func `a token somebody brought is left on the server`() async throws {
        let server = try saved("a", isOwn: false)
        let bench = try bench([server])
        #expect(try await bench.library.forget(server) == .notOurs)
        #expect(bench.vault.secrets.isEmpty)
        #expect(self.server.tokens.count == 1)
    }

    @Test func `a server that does not answer is forgotten all the same, and the person is told about the token`() async throws {
        let bench = try bench([saved("a")])
        server.refuseDeletions(with: .unreachable("timed out"))
        #expect(try await bench.library.forget(saved("a")) == .left("Le serveur ne répond pas. timed out"))
        #expect(bench.vault.secrets.isEmpty)
        #expect(bench.library.servers.isEmpty)
    }

    /// What recent versions do for `root@pam`, and every version for an account that manages nobody.
    @Test func `a token that may not delete itself is told in plain words`() async throws {
        let bench = try bench([saved("a")])
        server.refuseDeletions(with: .forbidden("Permission check failed"))
        #expect(try await bench.library.forget(saved("a")) == .left("Proxmox ne laisse pas un jeton de ce compte se supprimer lui-même."))
    }

    @Test func `a token that is gone already is no news`() async throws {
        let bench = try bench([saved("a")])
        server.refuseDeletions(with: .signInRefused)
        #expect(try await bench.library.forget(saved("a")) == .deleted)
    }

    @Test func `a Keychain that refuses keeps the server in the list, unless the person insists`() async throws {
        let bench = try bench([saved("a")])
        bench.vault.refuse(.denied)
        await #expect(throws: NotKept(explanation: "Le trousseau n’a pas été ouvert à Trame.")) { try await bench.library.forget(saved("a")) }
        #expect(bench.library.servers.count == 1)
        #expect(server.tokens.count == 1)

        // Without the secret, nobody can delete the token.
        let fate = try await bench.library.forget(saved("a"), leavingSecret: true)
        #expect(fate == .left("Sans son secret, Trame ne peut plus le supprimer."))
        #expect(bench.library.servers.isEmpty)
    }

    @Test func `the file of the servers holds no secret, and one bad entry does not take the others with it`() async throws {
        let bench = try bench([saved("a", at: "pve.maison.lan:443"), saved("b", at: "[fd00::1]"), saved("c", at: "[fd00::1]:8443")])
        let text = try String(contentsOf: bench.shelf.file, encoding: .utf8)
        #expect(!text.contains(APIToken.sample.secret))
        #expect(bench.shelf.read().map(\.address.displayName) == ["pve.maison.lan:443", "fd00::1", "[fd00::1]:8443"])

        try Data(text.replacing("fd00::1\"", with: "192.168.1\"").utf8).write(to: bench.shelf.file)
        #expect(bench.shelf.read().map(\.name) == ["a", "c"])
        try Data("{".utf8).write(to: bench.shelf.file)
        #expect(bench.shelf.read().isEmpty)
    }
}

struct ConnectionTextTests {
    private let root = UserID(name: "root", realm: "pam")

    @Test(arguments: [
        ("MacBook Pro de Aris", "trame-macbook-pro-de-aris-7c1e"), ("Mac mini d’Élodie (2)", "trame-mac-mini-d-elodie-2-7c1e"),
        ("Åsas «dator» 🖥️", "trame-asas-dator-7c1e"), ("小明的MacBook", "trame-xiao-ming-demacbook-7c1e"), ("🖥️", "trame-7c1e"), ("", "trame-7c1e"),
    ])
    func `a token is named after the app and the Mac, the way Proxmox wants it`(mac: String, name: String) throws {
        #expect(ThisMac(name: mac, mark: "7c1e").tokenName(for: root) == name)
        #expect(name.wholeMatch(of: /[A-Za-z][A-Za-z0-9.\-_]+/) != nil)
        #expect(throws: Never.self) { try APIToken(id: "\(root)!\(name)", secret: APIToken.sample.secret) }
    }

    /// Longer, Proxmox would open no console with it.
    @Test func `with its account, the name of a token holds in 64 characters`() {
        let mac = ThisMac(name: String(repeating: "Le très long nom de mon Mac ", count: 4), mark: "7c1e")
        for user in [root, UserID(name: "prenom.nom-compose@entreprise.example.com", realm: "annuaire")] {
            let whole = "\(user)!\(mac.tokenName(for: user))"
            #expect(whole.count <= 64)
            #expect(whole.contains("!trame-") && whole.hasSuffix("-7c1e") && !whole.contains("--"))
        }
    }

    @Test func `two Macs of the same name have two tokens`() {
        #expect(ThisMac(name: "MacBook Pro", mark: "7c1e").tokenName(for: root) != ThisMac(name: "MacBook Pro", mark: "90ab").tokenName(for: root))
        #expect(ThisMac.current.mark.wholeMatch(of: /[0-9a-f]{4}/) != nil)
        #expect(ThisMac.current.mark == ThisMac.current.mark)
    }

    @Test(arguments: [
        ("root", "pam", "root@pam"), (" root ", "pve", "root@pve"), ("root@pam", "pve", "root@pam"), ("jean@example.com", "ldap", "jean@example.com@ldap"),
        ("jean@example.com@ldap", "pam", "jean@example.com@ldap"),
    ])
    func `an account can be typed the way Proxmox writes it`(typed: String, realm: String, user: String) throws {
        let read = try #require(UserID(typed: typed, in: realm, among: Realm.usual + [Realm(id: "ldap", name: "Annuaire")]))
        #expect("\(read)" == user)
    }

    @Test(arguments: ["", "  ", "@pam", "ro ot", "root:x", "a/b", String(repeating: "a", count: 61)])
    func `an account Proxmox would turn down is not sent`(typed: String) {
        #expect(UserID(typed: typed, in: "pam", among: Realm.usual) == nil)
    }

    @Test func `a server is named after its host`() throws {
        func name(_ nodes: [String], _ certificate: String?, _ address: String, _ taken: [String] = []) throws -> String {
            let snapshot = ClusterSnapshot(nodes: nodes.map { Node(id: $0, state: .offline) }, machines: [], storages: [])
            return ServerName.suggested(by: nodes.isEmpty ? nil : snapshot, certificate: certificate, address: try ServerAddress(parsing: address), besides: taken)
        }
        #expect(try name(["aris"], "autre.lan", "192.168.1.125") == "aris")
        #expect(try name(["pve1", "pve2"], "pve2.maison.lan", "192.168.1.125") == "pve2")
        #expect(try name([], "*.maison.lan", "pve.maison.lan") == "pve")
        #expect(try name([], nil, "192.168.1.125") == "192.168.1.125")
        #expect(try name([], nil, "fd00::1") == "fd00::1")
        #expect(try name(["aris"], nil, "10.0.0.2", ["Aris", "aris 2"]) == "aris 3")
        #expect(ServerName.flaw(in: "ARIS", besides: ["aris"]) != nil)
        #expect(ServerName.flaw(in: "maison", besides: ["aris"]) == nil)
    }

    /// Nobody answers: is it the Wi-Fi, or Tailscale?
    @Test(arguments: [
        ("192.168.1.125", Whereabouts.local), ("10.0.0.2", .local), ("172.20.0.1", .local), ("172.32.0.1", .elsewhere), ("fd00::1", .local), ("fe80::1", .local),
        ("proxmox-maison", .local), ("pve.maison.lan", .local), ("pve.local", .local), ("100.101.7.20", .tailscale), ("100.20.0.1", .elsewhere),
        ("fd7a:115c:a1e0::1", .tailscale), ("pve.tail1234.ts.net", .tailscale), ("pve.exemple.com", .elsewhere), ("203.0.113.9", .elsewhere), ("2001:db8::1", .elsewhere),
    ])
    func `an address says which network leads there`(address: String, whereabouts: Whereabouts) throws {
        #expect(Whereabouts(of: try ServerAddress(parsing: address)) == whereabouts)
    }

    /// Written on 30 December 2026. Whoever changes the format has to go on reading this one.
    @Test func `the list of an earlier version is read again`() throws {
        let written = #"""
        [{"address":"proxmox-maison","id":"7F0C","name":"maison","token":{"id":"root@pam!trame-mac-7c1e","isOwn":true},
          "trust":{"pinned":{"_0":{"bytes":"AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8="}}}},
         {"address":"pve.exemple.com:443","id":"90AB","name":"bureau","token":{"id":"jean@pve!maison","isOwn":false},"trust":{"system":{}}}]
        """#
        let servers = try JSONDecoder().decode([SavedServer].self, from: Data(written.utf8))
        #expect(servers.map(\.address.displayName) == ["proxmox-maison", "pve.exemple.com:443"])
        guard case .pinned(let fingerprint) = servers[0].trust else { return #expect(Bool(false), "a certificate was accepted") }
        #expect("\(fingerprint)".hasPrefix("00:01:02:03:04:05:06:07:08:09:0A:0B"))
        #expect(servers[1].trust == .system && !servers[1].token.isOwn)
        #expect(servers[1].token.user == "jean@pve")
    }

    @Test func `a certificate is only asked about when something about it is new`() {
        let (first, second, vouched) = (PresentedCertificate.first, PresentedCertificate.second, PresentedCertificate.vouchedFor)
        #expect(CertificateQuestion(first, knowing: nil)?.reason == .unknown)
        #expect(CertificateQuestion(vouched, knowing: nil) == nil)
        #expect(CertificateQuestion(first, knowing: .pinned(first.fingerprint)) == nil)
        #expect(CertificateQuestion(second, knowing: .pinned(first.fingerprint))?.reason == .replaced(first.fingerprint))
        // Even one the Mac vouches for: the person accepted another.
        #expect(CertificateQuestion(vouched, knowing: .pinned(first.fingerprint))?.reason == .replaced(first.fingerprint))
        #expect(CertificateQuestion(first, knowing: .system)?.reason == .disowned)
        #expect(CertificateQuestion(vouched, knowing: .system) == nil)
    }
}

// What the tests run on.

/// A Mac with its list and its Keychain, in front of a server. Nothing of it outlives the test.
private final class Bench {
    let shelf = ServerShelf(file: .temporaryDirectory.appending(path: "trame-\(UUID().uuidString)/servers.json"))
    let vault: MemoryVault
    let library: ServerLibrary

    init(_ server: FakeProxmox) {
        vault = MemoryVault([:])
        library = ServerLibrary(copy: .sample, shelf: shelf, vault: vault, door: server)
    }

    init(_ server: FakeProxmox, servers: [SavedServer], secrets: [String: String]) throws {
        try shelf.write(servers)
        vault = MemoryVault(secrets)
        library = ServerLibrary(copy: .sample, shelf: shelf, vault: vault, door: server)
    }

    deinit { try? FileManager.default.removeItem(at: shelf.file.deletingLastPathComponent()) }
}

private final class MemoryVault: SecretVault {
    private let state: Mutex<(secrets: [String: String], refusal: VaultRefusal?)>

    init(_ secrets: [String: String]) { state = Mutex((secrets, nil)) }

    var secrets: [String: String] { state.withLock { $0.secrets } }
    func refuse(_ refusal: VaultRefusal?) { state.withLock { $0.refusal = refusal } }

    nonisolated func secret(of server: SavedServer.ID) throws(VaultRefusal) -> String? { try change { $0[server] } }
    nonisolated func keep(_ token: APIToken, of server: SavedServer.ID) throws(VaultRefusal) { try change { $0[server] = token.secret } }
    nonisolated func erase(_ server: SavedServer.ID) throws(VaultRefusal) { try change { $0[server] = nil } }

    private nonisolated func change<Value: Sendable>(_ body: (inout [String: String]) -> Value) throws(VaultRefusal) -> Value {
        let result: Result<Value, VaultRefusal> = state.withLock { state in
            if let refusal = state.refusal { return .failure(refusal) }
            return .success(body(&state.secrets))
        }
        return try result.get()
    }
}

/// A Proxmox in memory, as one meets it: its certificate, an account, sometimes a code, and the tokens it has given.
private nonisolated final class FakeProxmox: ServerDoor {
    static let password = "le bon"

    private struct State {
        var certificate = PresentedCertificate.first
        var realms: [ServerProbe.Realm] = [.init(id: "pam", title: "Linux PAM standard authentication"), .init(id: "pve", title: "Proxmox VE authentication server")]
        var probeError: ProxmoxError?
        var deletionError: ProxmoxError?
        var accounts: Set<String> = ["root@pam"]
        var hasCode = false
        var isHeldBack = false
        var holdsAnswers = false
        var isSilent = false
        var tokens: [String: String] = [:]
        var requests: [String] = []
        var passwords: [String] = []
    }

    private let state = Mutex(State())
    private let mac = ThisMac(name: "Mac d’Aris", mark: "7c1e")

    var tokens: [String: String] { state.withLock { $0.tokens } }
    var requests: [String] { state.withLock { $0.requests } }
    /// Those that reached it.
    var passwords: [String] { state.withLock { $0.passwords } }

    func show(_ certificate: PresentedCertificate) { state.withLock { $0.certificate = certificate } }
    func offer(_ realms: [ServerProbe.Realm]) { state.withLock { $0.realms = realms } }
    func answerProbes(with error: ProxmoxError?) { state.withLock { $0.probeError = error } }
    func refuseDeletions(with error: ProxmoxError) { state.withLock { $0.deletionError = error } }
    func accept(_ account: String) { state.withLock { _ = $0.accounts.insert(account) } }
    func wantsCode() { state.withLock { $0.hasCode = true } }
    func give(_ token: String, secret: String) { state.withLock { $0.tokens[token] = secret } }
    func holdBack() { state.withLock { ($0.isHeldBack, $0.probeError) = (true, .unreachable("offline")) } }
    func letThrough() { state.withLock { ($0.isHeldBack, $0.probeError) = (false, nil) } }
    func fallSilent() { state.withLock { $0.isSilent = true } }
    func holdAnswers() { state.withLock { $0.holdsAnswers = true } }
    func releaseAnswers() { state.withLock { $0.holdsAnswers = false } }

    func probe(_ address: ServerAddress) async throws(ProxmoxError) -> ServerProbe {
        let state = state.withLock { state in
            state.requests.append("probe \(address.displayName)")
            return state
        }
        if let error = state.probeError { throw error }
        return ServerProbe(certificate: state.certificate, realms: state.realms)
    }

    func waitForLocalNetwork(to address: ServerAddress, isHeldBack: @MainActor @Sendable () -> Void) async -> Bool {
        guard state.withLock({ $0.isHeldBack }) else { return false }
        await isHeldBack()
        while state.withLock({ $0.isHeldBack }) { await Task.yield() }
        return true
    }

    func signIn(as user: UserID, password: String, at place: TrustedAddress) async throws(ProxmoxError) -> SignInAnswer {
        while state.withLock({ $0.holdsAnswers }) { await Task.yield() }
        let state = state.withLock { state in
            // Judged before a byte of the request leaves.
            if place.trust.accepts(state.certificate) { state.passwords.append(password) }
            return state
        }
        guard place.trust.accepts(state.certificate) else { throw .untrustedCertificate(state.certificate) }
        guard password == Self.password, state.accounts.contains("\(user)") else { throw .signInRefused }
        guard state.hasCode else { return .signedIn(try createToken(for: user)) }
        return .codeWanted { code throws(ProxmoxError) in
            guard code == "123456" else { throw .signInRefused }
            return try self.createToken(for: user)
        }
    }

    /// Of the same name, it takes the place of the one before.
    private func createToken(for user: UserID) throws(ProxmoxError) -> APIToken {
        guard let token = try? APIToken(id: "\(user)!\(mac.tokenName(for: user))", secret: UUID().uuidString) else { throw .rejected("invalid format") }
        give(token.id, secret: token.secret)
        return token
    }

    func enterAsRoot(password: String, at place: TrustedAddress) async throws(ProxmoxError) -> RootAnswer { throw .signInRefused }

    func link(with key: ServerKey, rootPass: @escaping RootPass) -> any ServerLink {
        let isSilent = state.withLock { $0.isSilent }
        if !isSilent, tokens[key.token.id] == key.token.secret { return RecordedLink() }
        let configuration = URLSessionConfiguration.proxmox
        configuration.protocolClasses = [isSilent ? SilentProtocol.self : RefusingProtocol.self]
        return ProxmoxClient(api: ProxmoxAPI(address: key.place.address, trust: .system, credential: .token(key.token), configuration: configuration))
    }

    func delete(token id: String, with key: ServerKey) async throws(ProxmoxError) {
        let error = state.withLock { state in
            if state.deletionError == nil { state.tokens[id] = nil }
            return state.deletionError
        }
        if let error { throw error }
    }
}

/// Answers what Proxmox does to a token it does not know.
private nonisolated final class RefusingProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url, let response = HTTPURLResponse(url: url, statusCode: 401, httpVersion: "HTTP/1.1", headerFields: nil) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocolDidFinishLoading(self)
    }
}

/// Nobody there.
private nonisolated final class SilentProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() { client?.urlProtocol(self, didFailWithError: URLError(.timedOut)) }
}

private nonisolated extension PresentedCertificate {
    static let first = PresentedCertificate(fingerprint: CertificateFingerprint(certificate: Data("first".utf8)), commonName: "aris.lan", isTrustedBySystem: false)
    static let second = PresentedCertificate(fingerprint: CertificateFingerprint(certificate: Data("second".utf8)), commonName: "aris.lan", isTrustedBySystem: false)
    static let vouchedFor = PresentedCertificate(fingerprint: CertificateFingerprint(certificate: Data("vouched".utf8)), commonName: "pve.maison.lan", isTrustedBySystem: true)
}

private nonisolated extension APIToken {
    static let sample = try! APIToken(id: "root@pam!trame-mac-d-aris-7c1e", secret: "00000000-0000-4000-8000-000000000000")
}

private nonisolated extension ServerAddress {
    static let home = try! ServerAddress(parsing: "192.168.1.125")
}

private extension ServerLibrary.Copy {
    static var sample: Self { Self(sessions: [ServerSession(name: "copie", link: RecordedLink())], address: "proxmox-maison") }
}

private extension ConnectionFlow.Step {
    /// The one that was connected.
    var server: SavedServer.ID? {
        if case .connected(let id) = self { id } else { nil }
    }
}
