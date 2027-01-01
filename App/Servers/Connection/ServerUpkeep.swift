import SwiftUI

/// What the list of servers needs from the window: its sheets over it, the open servers kept up to date, and a place that always exists.
struct ServerUpkeep: ViewModifier {
    @Bindable var library: ServerLibrary
    @State private var news = NewsDesk()
    @Environment(Navigator.self) private var navigator

    func body(content: Content) -> some View {
        content
            .environment(library)
            .sheet(item: $library.errand) { errand in
                switch errand {
                case .connect(let flow): ConnectionSheet(flow: flow) { navigator.open(Place(server: $0, subject: .server)) }
                case .forget(let server): ForgetSheet(server: server, library: library)
                }
            }
            .task { await library.openAll() }
            // Starts again when one is opened, closed or replaced. One that is closed is not asked anything any more.
            .task(id: library.sessions.map(ObjectIdentifier.init)) {
                await withTaskGroup { group in
                    for session in library.sessions { group.addTask { await session.follow() } }
                }
            }
            .task(id: library.sessions.map(ObjectIdentifier.init)) { await news.follow(library.sessions) }
            .onChange(of: news.wanted) {
                guard let place = news.wanted else { return }
                news.forgetWanted()
                if library.ids.contains(place.server) { navigator.open(place) }
            }
            // The one that was on show may be gone: forgotten, or the copy once a server is there.
            .onChange(of: library.ids, initial: true) {
                if !library.ids.contains(navigator.place.server), let first = library.ids.first { navigator.open(Place(server: first, subject: .server)) }
            }
    }
}
