import Foundation
import Observation
import ProxmoxKit

/// The servers of the app: which ones it knows, and which of them are open.
@Observable
final class ServerLibrary {
    /// In the order in which they were connected.
    private(set) var servers: [KnownServer]
    /// What is being done to the list, in a sheet over the window.
    var errand: Errand?

    /// A copy to look around in as long as no server is known, and where its server was: the first address to try.
    private let copy: Copy
    /// Whether somebody has asked to see it. Until then the window shows the way in, and nothing that could be taken for a server.
    private(set) var isVisitingCopy: Bool
    private let shelf: ServerShelf
    private let vault: any SecretVault
    let door: any ServerDoor

    struct Copy {
        let sessions: [ServerSession]
        var address = ""

        /// When it was made.
        var date: Date? { sessions.first?.link.recordedAt }
    }

    enum Errand: Identifiable {
        case connect(ConnectionFlow)
        case forget(SavedServer)

        var id: String {
            switch self {
            case .connect(let flow): "connect \(flow.id)"
            case .forget(let server): "forget \(server.id)"
            }
        }
    }

    init(copy: Copy, isVisitingCopy: Bool = false, shelf: ServerShelf, vault: any SecretVault, door: any ServerDoor) {
        (self.copy, self.isVisitingCopy, self.shelf, self.vault, self.door) = (copy, isVisitingCopy, shelf, vault, door)
        servers = shelf.read().map { KnownServer(saved: $0, access: .opening) }
    }

    subscript(id: SavedServer.ID) -> KnownServer? { servers.first { $0.id == id } }

    /// Those that can be read, for the window to follow. One that is closed is left alone: asking again and again with a token it refuses is how one gets banned.
    var sessions: [ServerSession] { isAtDoor ? [] : servers.isEmpty ? copy.sessions : servers.compactMap(\.session) }

    /// All that the window can show, open or not.
    var ids: [ServerSession.ID] { servers.isEmpty ? sessions.map(\.id) : servers.map(\.id) }

    /// The way in is all there is to see.
    var isAtDoor: Bool { servers.isEmpty && !isVisitingCopy }

    /// When the copy was made. `nil` when there is none.
    var copyDate: Date? { copy.date }

    var names: [String] { servers.map(\.saved.name) }

    // What the menu of the servers asks for.

    /// The first server has a page of its own, the others come in a sheet over the window.
    func connect() {
        if servers.isEmpty { isVisitingCopy = false } else { errand = .connect(ConnectionFlow(library: self)) }
    }

    func visitCopy() { isVisitingCopy = true }

    /// For the page of the first server.
    func firstConnection() -> ConnectionFlow { ConnectionFlow(library: self, address: copy.address) }

    func signInAgain(to server: SavedServer) { errand = .connect(ConnectionFlow(library: self, renewing: server)) }

    func askToForget(_ server: SavedServer) { errand = .forget(server) }

    // Opening.

    /// One after the other: a locked Keychain then asks for its password once.
    func openAll() async {
        for server in servers {
            if case .opening = server.access { await open(server.id) }
        }
    }

    func open(_ id: SavedServer.ID) async {
        guard let saved = self[id]?.saved else { return }
        update(id) { $0.access = .opening }
        let access: KnownServer.Access
        do {
            let secret = try await vault.secret(of: id)
            // Something else in its place is as good as nothing.
            let token = secret.flatMap { try? APIToken(id: saved.token.id, secret: $0) }
            access = token.map { .open(session(of: saved, with: $0)) } ?? .secretGone
        } catch {
            access = .withheld(error)
        }
        update(id) { $0.access = access }
    }

    private func session(of server: SavedServer, with token: APIToken) -> ServerSession {
        let gate = RootGate { [door] password throws(ProxmoxError) in try await door.enterAsRoot(password: password, at: server.place) }
        let link = door.link(with: ServerKey(place: server.place, token: token)) { await gate.pass(for: $0) }
        return ServerSession(id: server.id, name: server.name, link: link, rootGate: gate)
    }

    private func update(_ id: SavedServer.ID, _ change: (inout KnownServer) -> Void) {
        guard let index = servers.firstIndex(where: { $0.id == id }) else { return }
        change(&servers[index])
    }

    // Changing the list. What is on show only changes once it is written.

    /// Takes in a server that has just let somebody in, or the new way into one that was there already.
    ///
    /// The secret goes first: a server that could not be opened again has no place in the list.
    func take(_ server: SavedServer, with token: APIToken) async throws(NotKept) {
        do { try await vault.keep(token, of: server.id) } catch { throw NotKept(explanation: error.explanation) }
        let entry = KnownServer(saved: server, access: .open(session(of: server, with: token)))
        var after = servers
        if let index = after.firstIndex(where: { $0.id == server.id }) { after[index] = entry } else { after.append(entry) }
        do {
            try write(after)
        } catch {
            if self[server.id] == nil { try? await vault.erase(server.id) }
            throw error
        }
    }

    func rename(_ id: SavedServer.ID, to name: String) throws(NotKept) {
        var after = servers
        guard let index = after.firstIndex(where: { $0.id == id }) else { return }
        after[index].saved.name = name
        try write(after)
        if case .open(let session) = after[index].access { session.name = name }
    }

    /// The certificate somebody has just accepted in place of the one they knew. The token is still good.
    func trust(_ certificate: PresentedCertificate, of id: SavedServer.ID) async throws(NotKept) {
        var after = servers
        guard let index = after.firstIndex(where: { $0.id == id }) else { return }
        after[index].saved.trust = certificate.trust
        try write(after)
        await open(id)
    }

    private func write(_ after: [KnownServer]) throws(NotKept) {
        do { try shelf.write(after.map(\.saved)) } catch { throw NotKept(explanation: "La liste des serveurs n’a pas pu être écrite. \(error.localizedDescription)") }
        servers = after
        // Neither the copy nor the first page is of any use from here on.
        if !after.isEmpty { isVisitingCopy = false }
    }

    // Forgetting.

    /// What became of the token on the server.
    enum TokenFate: Hashable {
        case deleted
        /// Somebody brought it: it may be in use elsewhere.
        case notOurs
        /// Still there, and why.
        case left(String)
    }

    /// Erases the secret and takes the server off the list, then deletes its token on the server, which may not answer.
    ///
    /// - Parameter leavingSecret: when the Keychain has already refused to let go of it.
    func forget(_ server: SavedServer, leavingSecret: Bool = false) async throws(NotKept) -> TokenFate {
        var secret: String?
        if !leavingSecret {
            do {
                secret = try await vault.secret(of: server.id)
                try await vault.erase(server.id)
            } catch { throw NotKept(explanation: error.explanation) }
        }
        let token = secret.flatMap { try? APIToken(id: server.token.id, secret: $0) }
        do {
            try write(servers.filter { $0.id != server.id })
        } catch {
            if let token { try? await vault.keep(token, of: server.id) }
            throw error
        }
        guard server.token.isOwn else { return .notOurs }
        guard let token else { return .left("Sans son secret, Trame ne peut plus le supprimer.") }
        return await delete(ServerKey(place: server.place, token: token))
    }

    /// Deletes a token of the app with the only thing it has: the token itself.
    func delete(_ key: ServerKey) async -> TokenFate {
        do {
            try await door.delete(token: key.token.id, with: key)
            return .deleted
        } catch .signInRefused {
            // Gone already.
            return .deleted
        } catch .forbidden {
            return .left("Proxmox ne laisse pas un jeton de ce compte se supprimer lui-même.")
        } catch {
            return .left(error.explanation)
        }
    }
}

/// Something that could not be written, in the Keychain or in the list. Nothing has changed.
nonisolated struct NotKept: Error, Hashable, Sendable {
    let explanation: String
}

nonisolated extension SavedServer {
    var place: TrustedAddress { TrustedAddress(address: address, trust: trust) }
}
