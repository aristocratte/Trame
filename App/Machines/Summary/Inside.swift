import ProxmoxKit

/// What is known of the inside of a machine that is on.
nonisolated enum Inside: Equatable, Sendable {
    /// Nobody has looked yet, or there is nobody to ask.
    case unknown
    /// Its agent is expected, and does not answer.
    case silent
    case seen(GuestReport)

    var report: GuestReport? {
        if case .seen(let report) = self { report } else { nil }
    }

    /// Looks again every minute, until the surrounding task is cancelled.
    @MainActor static func watch(_ machine: Machine, by link: any MachineExtrasLink, tell: (Inside) -> Void) async {
        // A system that has just started takes a while to get to its agent.
        var patience = (machine.load?.uptime ?? .zero) < .seconds(120) ? 12 : 0
        while !Task.isCancelled {
            var isEarly = false
            do throws(ProxmoxError) {
                let report = try await link.guestReport(of: machine)
                if Task.isCancelled { return }
                isEarly = report == nil && patience > 0
                if let report { tell(.seen(report)) } else if !isEarly { tell(.silent) }
            } catch {
                // A server that does not answer is said to be so at the top of the window.
            }
            patience -= 1
            try? await Task.sleep(for: .seconds(isEarly ? 10 : 60), tolerance: .seconds(3))
        }
    }
}
