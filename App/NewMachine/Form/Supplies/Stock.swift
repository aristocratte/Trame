import ProxmoxKit

/// Something machines share: the threads of a host, its memory, the room of a storage. And how a part of it is said, stepped, pulled and typed.
nonisolated protocol Stock: Equatable, Sendable {
    /// What one machine takes.
    associatedtype Part: Equatable, Sendable

    /// `nil` when nobody knows.
    var total: Double? { get }
    /// What the others have. Sometimes more than there is: Proxmox allows it.
    var taken: Double { get }

    func amount(of part: Part) -> Double
    /// `6` and `cœurs`, `1,5` and `Go`.
    func figure(of part: Part) -> (number: String, unit: String)
    /// `Il restera 3 threads`, `Il manquera 2,8 Go`.
    func outlook(leaving left: Double) -> String

    /// Between what it can be stepped.
    func reach(of part: Part) -> ClosedRange<Double>
    func step(_ part: Part, _ direction: HostPart.Direction) -> Part
    /// - Parameter x: where its edge is wanted.
    func pull(_ part: Part, to x: Double, on strip: StripLayout) -> Part
    /// What is typed over it. `nil` when it makes no sense.
    func read(_ text: String, over part: Part) -> Part?
}

nonisolated extension Stock {
    /// Below zero when more is promised than there is.
    func left(after part: Part) -> Double? { total.map { $0 - taken - amount(of: part) } }

    func strip(for part: Part, width: Double, span: Double? = nil) -> StripLayout? {
        total.flatMap { StripLayout(own: amount(of: part), of: $0, beside: taken, width: width, span: span) }
    }
}

/// The threads of a host, or its memory.
nonisolated extension HostSupply: Stock {
    var taken: Double { givenToOthers }

    func amount(of part: HostPart) -> Double { part.amount }
    func figure(of part: HostPart) -> (number: String, unit: String) { good.figure(part.amount) }
    func outlook(leaving left: Double) -> String { good.balance(left, isNow: false) }

    func reach(of part: HostPart) -> ClosedRange<Double> { part.reach(on: self) }

    func step(_ part: HostPart, _ direction: HostPart.Direction) -> HostPart {
        changing(part) { $0.step(direction, on: self) }
    }

    func pull(_ part: HostPart, to x: Double, on strip: StripLayout) -> HostPart {
        changing(part) { $0.pull(to: strip.amount(at: x), on: self, upTo: strip.span) }
    }

    func read(_ text: String, over part: HostPart) -> HostPart? {
        good.read(text, insteadOf: part.amount, on: total).map { amount in changing(part) { $0.give(amount, on: self) } }
    }

    private func changing(_ part: HostPart, _ change: (inout HostPart) -> Void) -> HostPart {
        var part = part
        change(&part)
        return part
    }
}
