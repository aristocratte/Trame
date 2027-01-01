import Observation
import ProxmoxKit
import SwiftUI

/// Something Proxmox measures, a machine or its host, and how its measures are read.
nonisolated struct UsageSource: Sendable {
    /// Two sources with the same name are the same thing.
    let id: String
    /// When the figures were taken, for a copy that does not talk to its server.
    let recordedAt: Date?
    let samples: @Sendable (HistorySpan) async throws(ProxmoxError) -> [UsageSample]
}

nonisolated extension UsageSource {
    init(_ machine: Machine, from link: any ServerLink) {
        self.init(id: "machine \(machine.id)", recordedAt: link.recordedAt) { span throws(ProxmoxError) in try await link.history(of: machine, over: span) }
    }

    init(host: Node.ID, from link: any ServerLink) {
        let overview = link.parts.overview
        self.init(id: "host \(host)", recordedAt: link.recordedAt) { span throws(ProxmoxError) in try await overview.history(of: host, over: span) }
    }
}

/// What Proxmox has measured, read again every minute: that is how often it adds a measure.
@Observable
final class UsageFeed {
    /// Oldest first. Whatever the period on show, the latest measures are in the last hour.
    private(set) var lastHour: [UsageSample] = []
    private(set) var trace: Reading<UsageTrace> = .pending
    private var source: String?

    /// Runs until the surrounding task is cancelled.
    func follow(_ source: UsageSource, over span: HistorySpan) async {
        if self.source != source.id {
            // Nothing of the previous one may show under the name of this one.
            self.source = source.id
            (lastHour, trace) = ([], .pending)
        }
        while !Task.isCancelled {
            let isRead = await read(source, over: span)
            try? await Task.sleep(for: .seconds(isRead ? 60 : 10), tolerance: .seconds(2))
        }
    }

    private func read(_ source: UsageSource, over span: HistorySpan) async -> Bool {
        async let recent = Self.samples(of: source, over: .hour)
        let shown = span == .hour ? await recent : await Self.samples(of: source, over: span)
        let latest = await recent.value
        // Late, this is about what was on show before.
        guard !Task.isCancelled else { return false }
        if let latest { lastHour = latest }

        let isNew = trace.value?.span != span
        switch shown {
        case .pending: return false
        case .ready(let samples):
            let trace = UsageTrace(samples, over: span, until: source.recordedAt ?? .now)
            withAnimation(isNew ? Motion.layout : nil) { self.trace = .ready(trace) }
            return true
        case .failed(let reason):
            // A network that hiccups does not take away what has been read.
            if isNew { withAnimation(Motion.state) { trace = .failed(reason) } }
            return false
        }
    }

    private nonisolated static func samples(of source: UsageSource, over span: HistorySpan) async -> Reading<[UsageSample]> {
        do { return .ready(try await source.samples(span)) } catch { return .failed(error.explanation) }
    }
}
