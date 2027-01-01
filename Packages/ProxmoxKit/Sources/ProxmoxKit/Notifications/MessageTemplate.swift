import Foundation

/// A text with places to fill in, `Alerte : {{ title }}`, that Proxmox writes with Handlebars.
///
/// This knows what a webhook needs of it: the values, `escape`, `json`, `url-encode`, and `if` with its comparisons. It shows what would leave, and finds what would not.
public struct MessageTemplate: Sendable {
    public enum Flaw: Error, Hashable, Sendable {
        /// `{{ title`, or an `if` without its end.
        case unclosed(String)
        /// `{{ mesage }}`: Proxmox would write nothing there.
        case unknownValue(String)
        /// `{{ shout title }}`: Proxmox would send nothing at all.
        case unknownHelper(String)
        /// Handlebars can do more than this knows. Proxmox may well understand.
        case elaborate(String)
    }

    private indirect enum Piece {
        case text(String)
        case value(Expression)
        case choice(Expression, then: [Piece], otherwise: [Piece])
    }

    private indirect enum Expression {
        case literal(JSONValue)
        case path(String)
        case call(String, [Expression])
    }

    private let pieces: [Piece]

    public init(_ text: String) throws(Flaw) {
        var rest = text[...]
        (pieces, _) = try Self.pieces(of: &rest, until: nil)
    }

    func filled(with values: JSONValue) throws(Flaw) -> String { try Self.write(pieces, values) }

    // Reading

    /// - Parameter block: the `if` it is in, that `{{else}}` or `{{/if}}` ends.
    private static func pieces(of rest: inout Substring, until block: String?) throws(Flaw) -> (pieces: [Piece], end: String) {
        var pieces: [Piece] = []
        while let opening = rest.firstRange(of: "{{") {
            let before = rest[..<opening.lowerBound]
            rest = rest[opening.upperBound...]
            if before.last == "\\" {
                pieces.append(.text(before.dropLast() + "{{"))
                continue
            }
            pieces.append(.text(String(before)))
            let end = rest.hasPrefix("!--") ? "--}}" : rest.hasPrefix("{") ? "}}}" : "}}"
            guard let closing = rest.firstRange(of: end) else { throw .unclosed("{{\(rest.prefix(24))") }
            let tag = rest[..<closing.lowerBound].trimmingCharacters(in: CharacterSet(charactersIn: "{&").union(.whitespacesAndNewlines))
            rest = rest[closing.upperBound...]
            if tag.hasPrefix("!") { continue }
            if let block, tag == "else" || tag == "/\(block)" { return (pieces, tag) }
            if tag == "else" || tag.hasPrefix("/") { throw .unclosed("{{\(tag)}}") }
            guard let sign = tag.first, "#>~^*".contains(sign) || tag.hasSuffix("~") else {
                pieces.append(.value(try expression(tag)))
                continue
            }
            guard let name = ["if", "unless"].first(where: { tag.hasPrefix("#\($0) ") }) else { throw .elaborate(tag) }
            let condition = try expression(String(tag.dropFirst(name.count + 2)))
            let first = try Self.pieces(of: &rest, until: name)
            let second = first.end == "else" ? try Self.pieces(of: &rest, until: name).pieces : []
            pieces.append(name == "if" ? .choice(condition, then: first.pieces, otherwise: second) : .choice(condition, then: second, otherwise: first.pieces))
        }
        if let block { throw .unclosed("{{#\(block)") }
        return (pieces + [.text(String(rest))], "")
    }

    /// `title`, `escape title`, `(eq severity "error")`
    private static func expression(_ text: String) throws(Flaw) -> Expression {
        var words = text.matches(of: /[()]|"[^"]*"|'[^']*'|[^\s()"']+/).map { String($0.output) }[...]
        func read() throws(Flaw) -> Expression {
            guard let word = words.popFirst() else { throw .unclosed(text) }
            if word == "(" {
                let inner = try call()
                guard words.popFirst() == ")" else { throw .unclosed(text) }
                return inner
            }
            if let quote = word.first, "\"'".contains(quote) { return .literal(.string(String(word.dropFirst().dropLast()))) }
            if let number = Int64(word) { return .literal(.integer(number)) }
            return ["true", "false"].contains(word) ? .literal(.bool(word == "true")) : .path(word)
        }
        func call() throws(Flaw) -> Expression {
            let first = try read()
            guard case .path(let name) = first, let next = words.first, next != ")" else { return first }
            var values: [Expression] = []
            while let next = words.first, next != ")" { values.append(try read()) }
            return .call(name, values)
        }
        let expression = try call()
        if !words.isEmpty { throw .unclosed(text) }
        return expression
    }

    // Writing

    private static func write(_ pieces: [Piece], _ values: JSONValue) throws(Flaw) -> String {
        var text = ""
        for piece in pieces {
            switch piece {
            case .text(let plain): text += plain
            case .value(let expression): text += try evaluate(expression, values).plain
            case .choice(let condition, let first, let second): text += try write(evaluate(condition, values).isTruthy ? first : second, values)
            }
        }
        return text
    }

    private static func evaluate(_ expression: Expression, _ values: JSONValue) throws(Flaw) -> JSONValue {
        switch expression {
        case .literal(let value): return value
        case .path(let path):
            var value = values
            for (index, key) in path.split(separator: ".").enumerated() {
                guard case .object(let fields) = value, let field = fields[String(key)] else {
                    // The fields differ from one notification to the next.
                    if index == 1, path.hasPrefix("fields.") { return .null }
                    throw .unknownValue(path)
                }
                value = field
            }
            return value
        case .call(let name, let expressions):
            var arguments: [JSONValue] = []
            for expression in expressions { arguments.append(try evaluate(expression, values)) }
            guard let answer = try helper(name, arguments) else {
                throw .unknownValue(expressions.compactMap { if case .path(let path) = $0 { path } else { nil } }.joined(separator: " "))
            }
            return answer
        }
    }

    /// `nil` when it cannot work on what it is given.
    private static func helper(_ name: String, _ values: [JSONValue]) throws(Flaw) -> JSONValue? {
        guard let first = values.first else { return nil }
        switch name {
        case "escape", "url-encode":
            guard case .string(let text) = first else { return nil }
            return .string(name == "escape" ? String(text.json.dropFirst().dropLast()) : text.inAddress)
        case "json": return .string(first.json)
        case "not": return .bool(!first.isTruthy)
        case "eq", "ne", "and", "or":
            guard values.count == 2 else { return nil }
            return .bool(name == "eq" ? first.json == values[1].json : name == "ne" ? first.json != values[1].json : name == "and" ? first.isTruthy && values[1].isTruthy : first.isTruthy || values[1].isTruthy)
        case "gt", "gte", "lt", "lte", "len", "lookup", "log": throw .elaborate(name)
        default: throw .unknownHelper(name)
        }
    }
}
