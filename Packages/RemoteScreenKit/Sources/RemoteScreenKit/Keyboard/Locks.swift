/// Which locks are lit on the keyboard of the machine.
struct Locks: OptionSet, Hashable, Sendable {
    let rawValue: UInt8

    static let scroll = Locks(rawValue: 1 << 0)
    static let num = Locks(rawValue: 1 << 1)
    static let caps = Locks(rawValue: 1 << 2)
}
