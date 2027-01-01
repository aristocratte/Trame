import ProxmoxKit

/// How far one is from the console of a machine.
nonisolated enum ConsoleStanding: Hashable {
    /// It is there.
    case live
    /// Being called, or about to be.
    case connecting
    case ended(ConsoleCall.Ending)

    /// The server is a copy: nobody answers behind it.
    case copy
    /// It never starts.
    case template
    /// Its host does not answer.
    case unknown
    /// Off, asleep or paused, and what gets it going.
    case resting(MachineCommand)
    /// Something is being done to it that has to end first.
    case busy

    /// What it runs with is being read.
    case reading
    case unreadable(String)
    /// The machine has no such console, for now.
    case closed(ConsoleKind, ConsoleOffer.Gap)

    /// - Parameter stage: of the last call. `nil` when there was none.
    init(of machine: Machine, doing job: MachineJob?, isCopy: Bool, way: Reading<ConsoleOffer.Way>, stage: ConsoleCall.Stage?) {
        let isPaused = if case .paused = machine.state { true } else { false }
        self = if isCopy {
            .copy
        // A line that answers knows better than the list of machines, which is a few seconds late.
        } else if stage == .live, !isPaused {
            .live
        } else if stage == .connecting, !isPaused {
            .connecting
        } else if machine.state == .template {
            .template
        } else if machine.state == .unknown {
            .unknown
        } else if let gap = Self.gap(in: way, isOff: machine.state == .stopped) {
            // The start it waits for may be on its way.
            if case .closed(_, .atNextStart) = gap, job?.turnsOff == true { .busy } else { gap }
        } else if machine.state == .stopped || isPaused {
            Self.rest(of: Situation(machine: machine, job: job, hasOtherNode: false))
        } else if case .ended(let ending) = stage {
            job?.breaksConsoles == true ? .busy : .ended(ending)
        } else {
            .connecting
        }
    }

    private static func rest(of situation: Situation) -> ConsoleStanding {
        guard let start = situation.main.first(where: { $0 == .start || $0 == .resume }), situation.allows(start) else { return .busy }
        return .resting(start)
    }

    /// Whichever console one asks for.
    var isOutOfReach: Bool {
        switch self {
        case .copy, .template, .unknown: true
        default: false
        }
    }

    /// What is missing for that console, `nil` when it can be opened.
    private static func gap(in way: Reading<ConsoleOffer.Way>, isOff: Bool) -> ConsoleStanding? {
        switch way {
        case .pending: .reading
        case .failed(let reason): .unreadable(reason)
        case .ready(let way): way.gap.flatMap { isOff && $0 == .atNextStart ? nil : .closed(way.kind, $0) }
        }
    }
}

extension MachineJob {
    /// The machine is off at some point before the end of it.
    nonisolated var turnsOff: Bool {
        switch self {
        case .power(.shutdown), .shutDown, .power(.stop), .power(.reboot), .power(.hibernate): true
        default: false
        }
    }

    /// The machine goes away and comes back: a console that ends meanwhile is only waiting for it.
    nonisolated var breaksConsoles: Bool {
        switch self {
        case .restoreSnapshot, .migrate, .power(.start): true
        default: turnsOff
        }
    }

    /// The machine is on at the end of it, whatever a list that is a few seconds late still says.
    nonisolated var turnsOn: Bool {
        switch self {
        case .power(.start), .power(.resume), .power(.reboot): true
        default: false
        }
    }
}
