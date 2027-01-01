import AppKit
import Observation
import ProxmoxKit
import UserNotifications

/// Tells the Mac what happens on the servers while somebody looks elsewhere. macOS asks whether it may the first time there is something to tell.
@Observable
final class NewsDesk: NSObject {
    /// What somebody has just clicked on.
    private(set) var wanted: Place?

    @ObservationIgnored private var reports: [ServerSession.ID: Report] = [:]
    @ObservationIgnored private var silences: [ServerSession.ID: Date] = [:]

    private nonisolated static let placeKey = "place"

    /// macOS only has one for an app in its bundle: neither a test nor a picture is.
    static var center: UNUserNotificationCenter? { Bundle.main.bundleIdentifier == nil ? nil : .current() }

    /// The kinds that are told, unless they have been switched off in the settings.
    static func key(of kind: News.Kind) -> String { "news.\(kind.rawValue)" }

    override init() {
        super.init()
        UserDefaults.standard.register(defaults: Dictionary(uniqueKeysWithValues: News.Kind.allCases.map { (Self.key(of: $0), true) }))
    }

    /// Runs until the surrounding task is cancelled.
    func follow(_ sessions: [ServerSession]) async {
        Self.center?.delegate = self
        while !Task.isCancelled {
            for session in sessions { await tell(news(of: session)) }
            try? await Task.sleep(for: .seconds(3), tolerance: .seconds(1))
        }
    }

    private func news(of session: ServerSession) -> [News] {
        guard session.link.recordedAt == nil, let snapshot = session.snapshot else { return [] }
        if session.failure == nil { silences[session.id] = nil } else if silences[session.id] == nil { silences[session.id] = .now }
        let report = Report(
            server: session.id, name: session.name, nodes: snapshot.nodes, machines: snapshot.machines, tasks: session.tasks,
            silence: silences[session.id].map { Date.now.timeIntervalSince($0) }
        )
        defer { reports[session.id] = report }
        return reports[session.id].map { News.between($0, report) } ?? []
    }

    private func tell(_ news: [News]) async {
        // Whoever is in front of the app sees it there.
        let told = news.filter { UserDefaults.standard.bool(forKey: Self.key(of: $0.kind)) }
        guard !told.isEmpty, !NSApp.isActive, let center = Self.center else { return }
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
        for one in told {
            let content = UNMutableNotificationContent()
            (content.title, content.body) = (one.title, one.detail)
            content.sound = one.kind == .done ? nil : .default
            content.userInfo = [Self.placeKey: one.place.rawValue]
            try? await center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
        }
    }

    func forgetWanted() { wanted = nil }
}

extension NewsDesk: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let text = response.notification.request.content.userInfo[NewsDesk.placeKey] as? String, let place = Place(rawValue: text) else { return }
        await MainActor.run {
            wanted = place
            NSApp.activate()
        }
    }
}
