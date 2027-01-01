/// Several values in one option: `local-lvm:vm-109-disk-0,size=32G`.
///
/// Keeps the order and the values it does not know, so that changing one leaves the others as they were.
public struct Fields: Hashable, Sendable {
    private var parts: [Part]

    private struct Part: Hashable {
        /// `nil` for a value written without a name.
        let name: String?
        var value: String
    }

    public init(_ text: String) {
        parts = text.split(separator: ",").compactMap { part in
            if part.allSatisfy(\.isWhitespace) { return nil }
            guard let equals = part.firstIndex(of: "=") else { return Part(name: nil, value: String(part)) }
            return Part(name: String(part[..<equals]), value: String(part[part.index(after: equals)...]))
        }
    }

    /// The value written without a name. Proxmox puts it first.
    public var main: String? {
        get { value(of: nil) }
        set { set(newValue, of: nil) }
    }

    public subscript(name: String) -> String? {
        get { value(of: name) }
        set { set(newValue, of: name) }
    }

    public var names: [String] { parts.compactMap(\.name) }

    public var isEmpty: Bool { parts.isEmpty }

    /// As Proxmox writes it.
    public var text: String {
        parts.map { part in part.name.map { "\($0)=\(part.value)" } ?? part.value }.joined(separator: ",")
    }

    /// The same values, in whatever order.
    func matches(_ other: Fields) -> Bool { Set(parts) == Set(other.parts) }

    /// Puts a value at the head, without a name when it has none.
    mutating func lead(with value: String, named name: String? = nil) {
        parts.removeAll { $0.name == name }
        parts.insert(Part(name: name, value: value), at: 0)
    }

    private func value(of name: String?) -> String? { parts.first { $0.name == name }?.value }

    private mutating func set(_ text: String?, of name: String?) {
        // A comma would start another value.
        let value = text?.filter { $0 != "," && !$0.isNewline }
        let place = parts.firstIndex { $0.name == name }
        switch (place, value) {
        case (let place?, let value?): parts[place].value = value
        case (let place?, nil): parts.remove(at: place)
        case (nil, let value?): parts.insert(Part(name: name, value: value), at: name == nil ? 0 : parts.endIndex)
        case (nil, nil): break
        }
    }
}
