import Foundation
import Observation
import ProxmoxKit

/// Connects a server from one form, as the web page of Proxmox does: where it is, who is asking, and one button.
///
/// Behind it things still go in order. The password waits until the server has been recognised: it is only ever sent to a `Doorstep`, and only an accepted certificate makes one.
@Observable
final class ConnectionFlow: Identifiable {
    private(set) var step = Step.form
    private(set) var progress = Progress.idle

    // The form. All of it stays there whatever is refused, except a password that has served or was refused itself.
    // Correcting a field takes back what was said about it. A field also writes what it already holds, when it gets the focus.
    var address = "" { didSet { if address != oldValue { correct(.address) } } }
    var way = Way.password { didSet { if way != oldValue { correct(.password) } } }
    var user = "root" { didSet { if user != oldValue { correct(.user) } } }
    var realm: Realm.ID = "pam" { didSet { if realm != oldValue { correct(.user) } } }
    var password = Secret() { didSet { if password != oldValue { correct(.password) } } }
    var tokenID = "" {
        didSet {
            if tokenID != oldValue { correct(.tokenID) }
            // Often copied whole, as it is in a script: its secret goes where it does not show.
            if let token = try? APIToken(id: tokenID, secret: "") { (tokenID, tokenSecret.text) = (token.id, token.secret) }
        }
    }
    var tokenSecret = Secret() { didSet { if tokenSecret != oldValue { correct(.tokenSecret) } } }
    private(set) var realms = Realm.usual

    /// The six digits, asked afterwards.
    var code = ""

    /// The server of the list that somebody signs in to again. `nil` for a new one.
    let renewed: SavedServer?
    private let library: ServerLibrary
    /// The server as it was recognised, for as long as the address stays the same: a wrong password is no reason to look at its certificate again.
    private var doorstep: Doorstep?
    private var work: Task<Void, Never>?

    enum Step {
        case form
        /// Nothing answers this one in the person's place, not even the Return key that has just sent the form.
        case certificate(CertificateQuestion, Found)
        /// The second factor of the account.
        case code(Doorstep, @Sendable (String) async throws(ProxmoxError) -> APIToken)
        /// The server has let the app in, and this Mac could not write it down.
        case keeping(Arrival)
        case connected(SavedServer.ID)
    }

    /// A field of the form.
    enum Entry: Hashable { case address, user, password, tokenID, tokenSecret }

    nonisolated enum Way: Hashable, Sendable { case password, token }

    enum Progress: Hashable {
        case idle
        case working
        /// macOS is asking the person whether the app may reach the local network.
        case heldBack
        /// What is in a field makes no sense, and nothing was tried, or the server turned it down.
        case refused(Entry, String)
        /// Nobody answers there, and why according to macOS.
        case silent(ServerAddress, String)
        /// Something answers there, and it is no Proxmox.
        case stranger(String)
        /// It is in the list already. For sure at the same address, most likely when only the certificate is the same: several servers can share one.
        case known(SavedServer, elsewhere: Found?)
        /// Nothing the form can mend by itself, in the words of Proxmox or of the Keychain.
        case failed(String)

        /// The field to go back to.
        var entry: Entry? {
            switch self {
            case .refused(let entry, _): entry
            case .heldBack, .silent, .stranger, .known: .address
            case .idle, .working, .failed: nil
            }
        }
    }

    /// What answers at an address.
    struct Found: Hashable {
        let address: ServerAddress
        let certificate: PresentedCertificate
        let realms: [Realm]
    }

    /// A server that has been recognised, and waits for somebody to sign in.
    struct Doorstep: Hashable {
        let place: TrustedAddress
        let realms: [Realm]
        /// `aris.lan`, the name in its certificate.
        let certificateName: String?

        fileprivate init(_ found: Found, trust: ServerTrust) {
            (place, realms, certificateName) = (TrustedAddress(address: found.address, trust: trust), found.realms, found.certificate.commonName)
        }
    }

    /// A server that has let somebody in, on its way to the list.
    struct Arrival {
        let server: SavedServer
        let token: APIToken
    }

    /// - Parameter address: where to look first. The person can change it.
    init(library: ServerLibrary, address: String = "") {
        (self.library, renewed) = (library, nil)
        self.address = address
    }

    init(library: ServerLibrary, renewing server: SavedServer) {
        (self.library, renewed) = (library, server)
        address = server.address.displayName
        if let at = server.token.user.lastIndex(of: "@") {
            (user, realm) = (String(server.token.user[..<at]), String(server.token.user[server.token.user.index(after: at)...]))
        }
        if !realms.contains(where: { $0.id == realm }) { realms.append(Realm(id: realm, name: realm)) }
    }

    // What the person does.

    /// The first field that still has to be filled.
    var missing: Entry? {
        if address.allSatisfy(\.isWhitespace) { return .address }
        return switch way {
        case .password: user.allSatisfy(\.isWhitespace) ? .user : password.isEmpty ? .password : nil
        case .token: tokenID.allSatisfy(\.isWhitespace) ? .tokenID : tokenSecret.isEmpty ? .tokenSecret : nil
        }
    }

    /// Whether there is enough to go on with.
    var isReady: Bool {
        switch step {
        case .form: missing == nil
        case .code: digits.count == Self.codeLength
        case .keeping: true
        case .certificate, .connected: false
        }
    }

    var isWorking: Bool { progress == .working || progress == .heldBack }

    /// Whether the server at the address of the form is the one whose certificate was accepted.
    var recognised: Doorstep? { doorstep.flatMap { $0.place.address == (try? ServerAddress(parsing: address)) ? $0 : nil } }

    static let codeLength = 6
    private var digits: String { code.filter(\.isASCIIDigit) }

    /// The one button, and the Return key.
    func proceed() {
        guard isReady, !isWorking else { return }
        switch step {
        case .form: send()
        case .code(let doorstep, let confirm): start { await self.confirm(confirm, at: doorstep) }
        case .keeping(let arrival): start { await self.keep(arrival) }
        case .certificate, .connected: return
        }
    }

    /// The person has looked at the certificate and says it is the right one. What was waiting goes on by itself.
    func trustCertificate() {
        guard case .certificate(_, let found) = step else { return }
        let doorstep = Doorstep(found, trust: found.certificate.trust)
        (self.doorstep, step, progress) = (doorstep, .form, .idle)
        if missing == nil { start { await self.enter(doorstep) } }
    }

    /// It has the certificate of a server of the list, and it is another one all the same.
    func goOnAnyway() {
        guard case .known(_, let found?) = progress else { return }
        start { await self.ask(about: found) }
    }

    var canGoBack: Bool {
        switch step {
        case .certificate, .code: true
        // The Keychain may still say yes: the token is not taken away under its feet.
        case .keeping: !isWorking
        case .form, .connected: false
        }
    }

    /// To the form, as it was.
    func goBack() {
        guard canGoBack else { return }
        if case .keeping(let arrival) = step { leave(arrival) }
        step = .form
        giveUp()
    }

    /// Stops trying. Nothing that was typed is lost.
    func giveUp() {
        work?.cancel()
        code = ""
        progress = .idle
    }

    /// The form is closed. Nothing stays behind: neither what was typed, nor a token nobody will use.
    func abandon() {
        if case .keeping(let arrival) = step, !isWorking { leave(arrival) }
        work?.cancel()
        forgetSecrets()
    }

    /// For the tests: comes back when nothing is going on any more.
    func settle() async { await work?.value }

    // What it leads to.

    private func start(_ operation: @escaping () async -> Void) {
        progress = .working
        work = Task { await operation() }
    }

    private func correct(_ entry: Entry) {
        switch progress {
        case .idle, .working: return
        case .failed: break
        default: guard (progress.entry == .address) == (entry == .address) else { return }
        }
        // macOS may still be asking about the other address.
        work?.cancel()
        progress = .idle
    }

    /// What makes no sense is said before anything is tried.
    private func send() {
        guard let address = try? ServerAddress(parsing: address) else {
            return progress = .refused(.address, "Il faut une adresse IP entière, un nom ou un lien.")
        }
        if renewed == nil, let known = library.servers.first(where: { $0.saved.address == address }) {
            return progress = .known(known.saved, elsewhere: nil)
        }
        if case .failure(let flaw) = account(among: realms) { return progress = .refused(flaw.entry, flaw.reason) }
        if let recognised { start { await self.enter(recognised) } } else { start { await self.reach(address) } }
    }

    private func reach(_ address: ServerAddress) async {
        do {
            let probe = try await library.door.probe(address)
            guard !Task.isCancelled else { return }
            await meet(Found(address: address, certificate: probe.certificate, realms: probe.realms.isEmpty ? Realm.usual : probe.realms.map(Realm.init)))
        } catch {
            guard case .unreachable = error else {
                if !Task.isCancelled { progress = .stranger(error.explanation) }
                return
            }
            if await library.door.waitForLocalNetwork(to: address, isHeldBack: { if !Task.isCancelled { self.progress = .heldBack } }) {
                guard !Task.isCancelled else { return }
                progress = .working
                return await reach(address)
            }
            if !Task.isCancelled { progress = .silent(address, error.explanation) }
        }
    }

    private func meet(_ found: Found) async {
        realms = found.realms
        if let first = realms.first, !realms.contains(where: { $0.id == realm }) {
            let missing = realm
            realm = first.id
            // The same name in another realm is somebody else.
            if way == .password { return progress = .refused(.user, "Ce serveur n’a pas le royaume «\u{00A0}\(missing)\u{00A0}».") }
        }
        if renewed == nil, let known = library.servers.first(where: { $0.saved.trust == .pinned(found.certificate.fingerprint) }) {
            progress = .known(known.saved, elsewhere: found)
        } else {
            await ask(about: found)
        }
    }

    /// Goes straight on when the certificate raises no question.
    private func ask(about found: Found) async {
        if let question = CertificateQuestion(found.certificate, knowing: renewed?.trust) {
            show(question, of: found)
        } else {
            let doorstep = Doorstep(found, trust: renewed?.trust ?? found.certificate.trust)
            self.doorstep = doorstep
            await enter(doorstep)
        }
    }

    /// Nothing goes on until somebody has answered.
    ///
    /// For a server that is new, what was typed waits for the answer. One that shows another certificate than before may be somebody else, and nothing waits for it.
    private func show(_ question: CertificateQuestion, of found: Found) {
        if question.reason != .unknown { forgetSecrets() }
        doorstep = nil
        (step, progress) = (.certificate(question, found), .idle)
    }

    private func enter(_ doorstep: Doorstep) async {
        switch account(among: doorstep.realms) {
        case .success(.user(let user)): await signIn(as: user, at: doorstep)
        case .success(.token(let token)): await arrive(with: token, isOwn: false, at: doorstep)
        case .failure(let flaw): progress = .refused(flaw.entry, flaw.reason)
        }
    }

    private func signIn(as user: UserID, at doorstep: Doorstep) async {
        do {
            let answer = try await library.door.signIn(as: user, password: password.text, at: doorstep.place)
            // Once somebody has given up, the field is theirs again.
            if !Task.isCancelled { password.forget() }
            switch answer {
            case .signedIn(let token): await arrive(with: token, isOwn: true, at: doorstep)
            case .codeWanted(let confirm): if !Task.isCancelled { (step, progress) = (.code(doorstep, confirm), .idle) }
            }
        } catch {
            stop(on: error, refusal: .refused(.password, "Compte ou mot de passe refusé."), at: doorstep)
        }
    }

    private func confirm(_ confirm: (String) async throws(ProxmoxError) -> APIToken, at doorstep: Doorstep) async {
        do {
            let token = try await confirm(digits)
            await arrive(with: token, isOwn: true, at: doorstep)
        } catch {
            stop(on: error, refusal: .failed("Code refusé."), at: doorstep)
        }
    }

    /// Reads the server once with its token: that is how a token somebody typed is checked, and how the server gets its name.
    private func arrive(with token: APIToken, isOwn: Bool, at doorstep: Doorstep) async {
        var snapshot: ClusterSnapshot?
        do {
            snapshot = try await library.door.link(with: ServerKey(place: doorstep.place, token: token), rootPass: { _ in nil }).snapshot()
        } catch {
            // A token that was just made is good, whatever becomes of the first reading.
            if !isOwn || error.isAboutCertificate { return stop(on: error, refusal: .refused(.tokenSecret, "Jeton refusé."), at: doorstep) }
        }
        let name = renewed?.name ?? ServerName.suggested(
            by: snapshot, certificate: doorstep.certificateName, address: doorstep.place.address, besides: library.names
        )
        let server = SavedServer(
            id: renewed?.id ?? UUID().uuidString, name: name, address: doorstep.place.address, trust: doorstep.place.trust,
            token: SavedServer.Token(id: token.id, isOwn: isOwn)
        )
        await keep(Arrival(server: server, token: token))
    }

    private func keep(_ arrival: Arrival) async {
        guard !Task.isCancelled else { return leave(arrival) }
        do {
            try await library.take(arrival.server, with: arrival.token)
            forgetSecrets()
            (step, progress) = (.connected(arrival.server.id), .idle)
        } catch {
            guard !Task.isCancelled else { return leave(arrival) }
            (step, progress) = (.keeping(arrival), .failed(error.explanation))
        }
    }

    /// Nobody will use the token that was made: it does not stay on the server.
    private func leave(_ arrival: Arrival) {
        guard arrival.server.token.isOwn else { return }
        Task { await library.delete(ServerKey(place: arrival.server.place, token: arrival.token)) }
    }

    private func stop(on error: ProxmoxError, refusal: Progress, at doorstep: Doorstep) {
        guard !Task.isCancelled else { return }
        switch error {
        case .untrustedCertificate(let certificate):
            guard let question = CertificateQuestion(certificate, knowing: doorstep.place.trust) else { return progress = .failed(error.explanation) }
            show(question, of: Found(address: doorstep.place.address, certificate: certificate, realms: doorstep.realms))
        case .signInRefused:
            password.forget()
            code = ""
            progress = refusal
        case .unreachable:
            if case .form = step { progress = .silent(doorstep.place.address, error.explanation) } else { progress = .failed(error.explanation) }
        default: progress = .failed(error.explanation)
        }
    }

    private func forgetSecrets() {
        password.forget()
        tokenSecret.forget()
        code = ""
    }

    // Who is asking, once what is typed makes sense.

    private enum Account {
        case user(UserID)
        case token(APIToken)
    }

    private struct Flaw: Error {
        let entry: Entry
        let reason: String
    }

    private func account(among realms: [Realm]) -> Result<Account, Flaw> {
        switch way {
        case .password:
            guard let user = UserID(typed: user, in: realm, among: realms) else {
                return .failure(Flaw(entry: .user, reason: "Proxmox n’accepte pas ce nom de compte."))
            }
            return .success(.user(user))
        case .token:
            do {
                return .success(.token(try APIToken(id: tokenID, secret: tokenSecret.text)))
            } catch .malformedID {
                return .failure(Flaw(entry: .tokenID, reason: "L’identifiant d’un jeton s’écrit root@pam!nom."))
            } catch {
                return .failure(Flaw(entry: .tokenSecret, reason: "Le secret d’un jeton a 36 caractères, tirets compris."))
            }
        }
    }
}

nonisolated extension ProxmoxError {
    fileprivate var isAboutCertificate: Bool {
        if case .untrustedCertificate = self { true } else { false }
    }
}
