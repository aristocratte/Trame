import Foundation
import ProxmoxKit

/// Where everything sits on a bar that stands for a whole host.
///
/// This machine starts from the left, the others lean on the right edge, and what nobody has lies in between.
nonisolated struct BarLayout: Equatable, Sendable {
    let supply: HostSupply
    let part: HostPart
    let width: Double
    let total: Double
    /// What the whole width stands for: the host, or this machine when it alone asks for more.
    let span: Double

    struct Stretch: Equatable, Sendable {
        let start: Double
        let end: Double
        var width: Double { max(0, end - start) }
    }

    /// Between two pieces.
    static let gap = 3.0
    /// Between a piece and the middle of a handle.
    static let room = 6.0

    /// - Parameter span: what the width stood for when the pull began, so that nothing moves under the pointer.
    init?(supply: HostSupply, part: HostPart, width: Double, span: Double? = nil) {
        guard let total = supply.total, total > 0, width > 0 else { return nil }
        self.supply = supply
        self.part = part
        self.width = width
        self.total = total
        self.span = max(span ?? 0, total, part.amount)
    }

    func x(of amount: Double) -> Double { min(1, max(0, amount / span)) * width }

    func amount(at x: Double) -> Double { x / width * span }

    /// How far this machine can go before it takes what others have been given.
    var limit: Double { max(0, total - supply.givenToOthers) }

    /// Where the handle is. Never so close to the left that nothing shows before it.
    var edge: Double { max(x(of: part.amount), Self.room + 3) }

    /// What nobody has.
    var free: Stretch? {
        part.amount < limit ? Stretch(start: edge + Self.room, end: x(of: limit)) : nil
    }

    /// What this machine still holds, and will give back.
    var leaving: Stretch? {
        let held = min(part.held, limit)
        return part.amount < held ? Stretch(start: edge + Self.room, end: x(of: held)) : nil
    }
}

extension BarLayout {
    /// Something this machine gets.
    nonisolated struct Piece: Equatable, Sendable, Identifiable {
        enum Kind: Equatable, Sendable {
            /// Its own, whatever happens.
            case kept
            /// Its host may take it back.
            case lent
            /// Somebody else has been promised it as well.
            case excess
            /// The host itself does not have it.
            case beyond
        }

        let kind: Kind
        let stretch: Stretch

        var id: Kind { kind }
    }

    var pieces: [Piece] {
        let last = edge - Self.room
        let end = part.amount > limit ? x(of: limit) : last
        // Where its own stops, when its host may take back the rest.
        let guaranteed = part.guaranteed.flatMap { $0 < min(part.amount, limit) ? x(of: $0) : nil }
        var pieces = [Piece(kind: .kept, stretch: Stretch(start: 0, end: guaranteed.map { $0 - Self.room } ?? end))]
        if let guaranteed { pieces.append(Piece(kind: .lent, stretch: Stretch(start: guaranteed + Self.room, end: end))) }
        if part.amount > limit {
            pieces.append(Piece(kind: .excess, stretch: Stretch(start: limit > 0 ? end + Self.gap : 0, end: min(last, x(of: total)))))
        }
        if part.amount > total {
            pieces.append(Piece(kind: .beyond, stretch: Stretch(start: x(of: total) + Self.gap, end: last)))
        }
        return pieces.filter { $0.stretch.width > 0 }
    }
}

extension BarLayout {
    /// Another machine, or several that are too thin to be told apart.
    nonisolated struct Neighbour: Equatable, Sendable, Identifiable {
        let shares: [HostSupply.Share]
        /// What this machine has not covered.
        let stretch: Stretch

        var id: Machine.ID { shares[0].id }
        var name: String { shares.count == 1 ? shares[0].name : "\(shares.count) autres" }
        var amount: Double { shares.reduce(0) { $0 + $1.amount } }
    }

    var neighbours: [Neighbour] {
        let thinnest = 12.0
        let isWide = { (share: HostSupply.Share) in x(of: share.amount) >= thinnest }
        let (wide, thin) = (supply.others.filter(isWide), supply.others.filter { !isWide($0) })
        // From the left, where the biggest is. When the others alone exceed the host, the edge cuts them.
        var start = total - supply.givenToOthers
        return (wide.map { [$0] } + [thin]).filter { !$0.isEmpty }.compactMap { shares in
            let end = start + shares.reduce(0) { $0 + $1.amount }
            defer { start = end }
            guard end > part.amount else { return nil }
            let left = start > part.amount ? x(of: start) + Self.gap : edge + Self.room
            return Neighbour(shares: shares, stretch: Stretch(start: left, end: max(left + 2, x(of: end))))
        }
    }
}

extension BarLayout {
    /// A stroke under the bar.
    nonisolated struct Mark: Equatable, Sendable, Identifiable {
        let amount: Double
        let x: Double
        /// `nil` for one that only helps to count.
        let label: String?
        /// Where the host stops: somewhere inside the bar when a machine asks for more.
        var isEnd = false

        var id: Double { amount }
    }

    /// As many as can be read, on round amounts, and always the end of the host.
    var marks: [Mark] {
        let spacing = 72.0
        let unit = supply.good.unit
        var interval = unit
        while x(of: interval) < spacing, interval < span { interval *= 2 }
        // Halfway between two figures, when there is something to count there.
        let step = interval > unit ? interval / 2 : interval
        let end = Mark(amount: total, x: x(of: total), label: supply.good.end(total), isEnd: true)
        let others = stride(from: 0, through: span, by: step).compactMap { amount -> Mark? in
            let distance = abs(x(of: amount) - end.x)
            guard distance > 1 else { return nil }
            let isNumbered = amount.truncatingRemainder(dividingBy: interval) == 0 && distance >= spacing * 0.7
            return Mark(amount: amount, x: x(of: amount), label: isNumbered ? String(Int(amount / unit)) : nil)
        }
        return (others + [end]).sorted { $0.amount < $1.amount }
    }
}
