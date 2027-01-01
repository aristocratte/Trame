import ProxmoxKit
import SwiftUI

/// How a server is doing, in the few words there is room for in a menu.
struct ServerStanding {
    let name: String
    /// What is worth saying next to its name wherever it shows. `nil` when all is well.
    let remark: (text: String, color: Color)?
    /// `Proxmox VE 8.4.21, 4 machines`, or the remark.
    let summary: String
    let tint: Color?
}

extension ServerStanding {
    init(_ server: KnownServer) {
        if let closure = server.closure {
            self.init(name: server.saved.name, remark: (closure.title, closure.color), summary: closure.title, tint: closure.color)
        } else if let session = server.session {
            self.init(session)
        } else {
            self.init(name: server.saved.name, remark: nil, summary: "Ouverture…", tint: nil)
        }
    }

    init(_ session: ServerSession) {
        let remark: (text: String, color: Color)? = if let date = session.link.recordedAt {
            ("Copie du \(date.brief)", Theme.secondary)
        } else if let failure = session.failure {
            (failure.word, Theme.danger)
        } else {
            nil
        }
        let count = session.snapshot?.machines.count
        let facts = [session.version.map { "Proxmox VE \($0)" }, count.map { $0 == 1 ? "1 machine" : "\($0) machines" }].compactMap(\.self)
        self.init(
            name: session.name, remark: remark, summary: remark?.text ?? (facts.isEmpty ? "Connexion…" : facts.joined(separator: ", ")),
            tint: session.failure == nil ? Theme.good : Theme.danger
        )
    }
}

nonisolated extension ProxmoxError {
    /// Next to the name of a server that was there a moment ago.
    fileprivate var word: String {
        if case .unreachable = self { "Ne répond pas" } else { "Erreur de lecture" }
    }
}

extension ServerLibrary {
    func standing(of id: ServerSession.ID) -> ServerStanding {
        self[id].map(ServerStanding.init) ?? sessions.first { $0.id == id }.map(ServerStanding.init) ?? ServerStanding(name: "", remark: nil, summary: "", tint: nil)
    }
}
