/// A value in an answer, with the path that leads to it, so that an error says where the problem is.
struct Payload: Sendable {
    let path: String
    let value: JSONValue

    /// A missing key gives an absent payload rather than `nil`, which would lose the path.
    subscript(key: String) -> Payload {
        guard case .object(let fields) = value, let field = fields[key] else {
            return Payload(path: "\(path).\(key)", value: .null)
        }
        return Payload(path: "\(path).\(key)", value: field)
    }

    /// Proxmox leaves a key out, sends null, or sends an empty text for the same thing: not set.
    var isAbsent: Bool {
        switch value {
        case .null, .string(""): true
        default: false
        }
    }

    func decode<Value: LooseValue>() throws(ProxmoxError) -> Value {
        guard !isAbsent, let decoded = Value(loose: value) else { throw mismatch(expected: Value.expectation) }
        return decoded
    }

    func decodeIfPresent<Value: LooseValue>() throws(ProxmoxError) -> Value? {
        isAbsent ? nil : try decode()
    }

    /// A processor load, 0 to 1. Proxmox reports slightly more for a machine that also keeps its host busy.
    func decodeShare() throws(ProxmoxError) -> Double {
        min(1, max(0, try decode()))
    }

    func elements() throws(ProxmoxError) -> [Payload] {
        guard case .array(let elements) = value else { throw mismatch(expected: "a list") }
        return elements.enumerated().map { Payload(path: "\(path)[\($0.offset)]", value: $0.element) }
    }

    /// Several texts, or none when they are left out.
    func texts() throws(ProxmoxError) -> [String] { isAbsent ? [] : try elements().map { element throws(ProxmoxError) in try element.decode() } }

    /// Sorted by key: a dictionary would give another order each time.
    var fields: [(key: String, payload: Payload)] {
        guard case .object(let fields) = value else { return [] }
        return fields.keys.sorted().map { ($0, self[$0]) }
    }

    private func mismatch(expected expectation: String) -> ProxmoxError {
        .unexpectedResponse(isAbsent ? "\(path): missing" : "\(path): expected \(expectation), found \(value)")
    }
}
