import Foundation

/// How Handlebars writes a value, and what it takes for true.
extension JSONValue {
    var plain: String {
        switch self {
        case .null: ""
        case .bool(let flag): String(flag)
        case .integer(let number): String(number)
        case .number(let number): String(number)
        case .string(let text): text
        case .array, .object: json
        }
    }

    var isTruthy: Bool {
        switch self {
        case .null: false
        case .bool(let flag): flag
        case .integer(let number): number != 0
        case .number(let number): number != 0
        case .string(let text): !text.isEmpty
        case .array(let values): !values.isEmpty
        case .object(let fields): !fields.isEmpty
        }
    }

    var json: String {
        switch self {
        case .null: "null"
        case .string(let text): text.json
        case .array(let values): "[\(values.map(\.json).joined(separator: ","))]"
        case .object(let fields): "{\(fields.keys.sorted().map { "\($0.json):\(fields[$0]?.json ?? "null")" }.joined(separator: ","))}"
        case .bool, .integer, .number: plain
        }
    }
}

extension String {
    var json: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        return (try? encoder.encode(self)).map { String(decoding: $0, as: UTF8.self) } ?? "\"\""
    }

    /// What Proxmox escapes, and nothing more.
    var inAddress: String {
        let kept = CharacterSet(charactersIn: " "..."~").subtracting(CharacterSet(charactersIn: ":/?#[]@!$&'()*+,;=% "))
        return addingPercentEncoding(withAllowedCharacters: kept) ?? self
    }
}
