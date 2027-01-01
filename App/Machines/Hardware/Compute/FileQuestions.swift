import ProxmoxKit

extension MachineFile {
    /// Whether something else than usual has been asked for.
    func isSet<Value>(_ setting: Setting<Value>) -> Bool {
        self[setting] != setting.fallback
    }

    /// How much a machine runs with now: nothing when it is off.
    func held(by machine: Machine, _ amount: (Configuration) -> Double) -> Double {
        guard machine.load != nil, let current = setup.value?.current else { return 0 }
        return amount(current)
    }
}
