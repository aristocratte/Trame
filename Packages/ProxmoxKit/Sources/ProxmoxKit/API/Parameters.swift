/// What goes with a call, sent in the order given.
///
/// Written as a literal, or filled in as the call takes shape: `parameters["vmstate"] = "1"`.
struct Parameters: ExpressibleByDictionaryLiteral, Sendable {
    private var pairs: [(name: String, value: String)]

    init(dictionaryLiteral pairs: (String, String)...) {
        self.pairs = pairs.map { (name: $0, value: $1) }
    }

    /// `nil` leaves a parameter out: Proxmox then does what it usually does.
    subscript(name: String) -> String? {
        get { pairs.first { $0.name == name }?.value }
        set {
            pairs.removeAll { $0.name == name }
            if let newValue { pairs.append((name, newValue)) }
        }
    }

    /// Several values under one name, each sent on its own: `exclude-path=/tmp&exclude-path=/srv/cache`. It is how Proxmox takes a list.
    mutating func add(_ values: [String], as name: String) { pairs += values.map { (name: name, value: $0) } }

    var isEmpty: Bool { pairs.isEmpty }

    /// `application/x-www-form-urlencoded`
    var formEncoded: String {
        pairs.map { "\($0.name.percentEncoded)=\($0.value.percentEncoded)" }.joined(separator: "&")
    }
}
