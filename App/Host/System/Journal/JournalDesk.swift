import Foundation
import Observation
import ProxmoxKit

/// When what is read of a journal was written.
nonisolated enum JournalPeriod: Hashable {
    /// The last lines, and those that come.
    case live
    case hour, day, week
    case date(Date)

    var title: String {
        switch self {
        case .live: "En direct"
        case .hour: "Dernière heure"
        case .day: "24 heures"
        case .week: "7 jours"
        case .date: "Un jour"
        }
    }

    /// - Parameter zone: of the host. A day starts at its midnight.
    func query(for service: HostService.ID?, zone: TimeZone, now: Date) -> JournalQuery {
        var query = JournalQuery(service: service, zone: zone)
        switch self {
        // One service may have been silent for hours.
        case .live: query.since = service == nil ? nil : now.addingTimeInterval(-86_400)
        case .hour: query.since = now.addingTimeInterval(-3_600)
        case .day: query.since = now.addingTimeInterval(-86_400)
        case .week: query.since = now.addingTimeInterval(-7 * 86_400)
        case .date(let date):
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = zone
            let start = calendar.startOfDay(for: date)
            (query.since, query.until) = (start, calendar.date(byAdding: .day, value: 1, to: start))
        }
        return query
    }
}

/// The journal of a host, as it is written.
@Observable
final class JournalDesk {
    struct Entry: Identifiable, Hashable {
        /// Its place, from the first one that was read.
        let id: Int
        let line: JournalLine
    }

    private(set) var entries: Reading<[Entry]> = .pending
    private let session: ServerSession
    private let node: Node.ID

    init(_ session: ServerSession, node: Node.ID) { (self.session, self.node) = (session, node) }

    /// Runs until the surrounding task is cancelled when it is live, and ends once all is there otherwise.
    func read(_ service: HostService.ID?, _ period: JournalPeriod) async {
        let link = session.link.parts.system
        entries = .pending
        let zone = (try? await link.clock(of: node)).flatMap { TimeZone(identifier: $0.zone) } ?? .current
        let query = period.query(for: service, zone: zone, now: .now)
        var mark: JournalPage.Mark?
        repeat {
            let page = await Reading { [node, mark] () async throws(ProxmoxError) in try await link.journal(of: node, query, after: mark) }
            if Task.isCancelled { return }
            switch page {
            case .ready(let page):
                let known = entries.value ?? []
                if !page.lines.isEmpty || known.isEmpty { entries = .ready(known + page.lines.enumerated().map { Entry(id: known.count + $0, line: $1) }) }
                mark = page.end
            // One that does not answer for a moment has written nothing less.
            case .failed(let reason): if entries.value == nil { entries = .failed(reason) }
            case .pending: break
            }
        } while period == .live ? (try? await Task.sleep(for: .seconds(2))) != nil : false
    }
}
