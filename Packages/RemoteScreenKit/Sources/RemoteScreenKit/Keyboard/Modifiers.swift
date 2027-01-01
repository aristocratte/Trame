/// The keys held to change what another one does. Left and right are two keys for a machine.
struct Modifiers: OptionSet, Hashable, Sendable {
    let rawValue: UInt16

    static let shift = Modifiers(rawValue: 1 << 0), rightShift = Modifiers(rawValue: 1 << 1)
    static let control = Modifiers(rawValue: 1 << 2), rightControl = Modifiers(rawValue: 1 << 3)
    static let option = Modifiers(rawValue: 1 << 4), rightOption = Modifiers(rawValue: 1 << 5)
    static let command = Modifiers(rawValue: 1 << 6), rightCommand = Modifiers(rawValue: 1 << 7)
    /// Whether it is lit, not whether it is held.
    static let capsLock = Modifiers(rawValue: 1 << 8)

    static let shifts: Modifiers = [.shift, .rightShift]
    static let controls: Modifiers = [.control, .rightControl]
    static let options: Modifiers = [.option, .rightOption]
    static let commands: Modifiers = [.command, .rightCommand]

    /// Those that are held, one by one.
    static let keys: [Modifiers] = [.shift, .rightShift, .control, .rightControl, .option, .rightOption, .command, .rightCommand]

    func has(_ others: Modifiers) -> Bool { !isDisjoint(with: others) }

    /// The key that does the same on a PC.
    var place: ScanCode {
        switch self {
        case .rightShift: .rightShift
        case .control: .control
        case .rightControl: .rightControl
        case .option: .alt
        case .rightOption: .altGr
        case .command: .super
        case .rightCommand: .rightSuper
        default: .shift
        }
    }
}
