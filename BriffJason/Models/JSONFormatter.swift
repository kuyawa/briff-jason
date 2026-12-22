import Foundation

/// The three formatting styles the Indent control cycles between. The stored
/// value is the cycle cursor: a new document starts at `compact`, so the first
/// press produces 4-space multiline JSON. The next presses go
/// 4 spaces → 2 spaces → single line → 4 spaces.
enum JSONIndentation: Int, CaseIterable, Sendable {
    case compact = 0
    case two = 2
    case four = 4

    var next: JSONIndentation {
        switch self {
        case .compact: .four
        case .four: .two
        case .two: .compact
        }
    }

    /// The action that applying this style performs.
    var actionTitle: String {
        switch self {
        case .compact: "Minify to one line"
        case .two: "Format with 2 spaces"
        case .four: "Format with 4 spaces"
        }
    }

    var currentTitle: String {
        switch self {
        case .compact: "single line"
        case .two: "2 spaces"
        case .four: "4 spaces"
        }
    }

    /// One single-character indicator per target style: right chevron for
    /// 4 spaces, left chevron for 2 spaces, and a dash for a single line.
    var symbolName: String {
        switch self {
        case .compact: "minus"
        case .two: "chevron.left"
        case .four: "chevron.right"
        }
    }
}

/// Deterministic pretty-printing and single-line minification for the ordered
/// syntax tree. Formatting is data-preserving: it re-encodes strings and emits
/// number lexemes unchanged.
enum JSONFormatter {
    static func format(_ source: String, indentation: JSONIndentation) throws -> String {
        let value = try JSONParser.parse(source)
        if indentation == .compact {
            return minified(value)
        }
        return prettyPrinted(value, indentWidth: indentation.rawValue) + "\n"
    }

    static func minified(_ value: JSONValue) -> String {
        var writer = CompactWriter()
        writer.write(value)
        return writer.output
    }

    static func prettyPrinted(_ value: JSONValue, indentWidth: Int) -> String {
        var writer = Writer(indentWidth: max(0, indentWidth))
        writer.write(value, depth: 0)
        return writer.output
    }

    static func encodedString(_ string: String) -> String {
        var result = "\""
        for scalar in string.unicodeScalars {
            switch scalar.value {
            case 0x22: result += "\\\""
            case 0x5C: result += "\\\\"
            case 0x08: result += "\\b"
            case 0x0C: result += "\\f"
            case 0x0A: result += "\\n"
            case 0x0D: result += "\\r"
            case 0x09: result += "\\t"
            case 0x00...0x1F:
                result += String(format: "\\u%04x", scalar.value)
            default:
                result.unicodeScalars.append(scalar)
            }
        }
        result += "\""
        return result
    }

    private struct Writer {
        let indentWidth: Int
        var output = ""

        private mutating func indent(_ depth: Int) {
            guard indentWidth > 0, depth > 0 else { return }
            output += String(repeating: " ", count: depth * indentWidth)
        }

        mutating func write(_ value: JSONValue, depth: Int) {
            switch value {
            case .object(let members):
                guard !members.isEmpty else {
                    output += "{}"
                    return
                }
                output += "{\n"
                for (offset, member) in members.enumerated() {
                    indent(depth + 1)
                    output += JSONFormatter.encodedString(member.key)
                    output += ": "
                    write(member.value, depth: depth + 1)
                    if offset < members.count - 1 { output += "," }
                    output += "\n"
                }
                indent(depth)
                output += "}"

            case .array(let items):
                guard !items.isEmpty else {
                    output += "[]"
                    return
                }
                output += "[\n"
                for (offset, item) in items.enumerated() {
                    indent(depth + 1)
                    write(item, depth: depth + 1)
                    if offset < items.count - 1 { output += "," }
                    output += "\n"
                }
                indent(depth)
                output += "]"

            case .string(let string):
                output += JSONFormatter.encodedString(string)
            case .number(let lexeme):
                output += lexeme
            case .boolean(let flag):
                output += flag ? "true" : "false"
            case .null:
                output += "null"
            }
        }
    }

    /// Emits the same ordered tree on one line. Whitespace inside strings is
    /// part of the data and goes through `encodedString` unchanged.
    private struct CompactWriter {
        var output = ""

        mutating func write(_ value: JSONValue) {
            switch value {
            case .object(let members):
                output += "{"
                for (offset, member) in members.enumerated() {
                    if offset > 0 { output += "," }
                    output += JSONFormatter.encodedString(member.key)
                    output += ":"
                    write(member.value)
                }
                output += "}"

            case .array(let items):
                output += "["
                for (offset, item) in items.enumerated() {
                    if offset > 0 { output += "," }
                    write(item)
                }
                output += "]"

            case .string(let string):
                output += JSONFormatter.encodedString(string)
            case .number(let lexeme):
                output += lexeme
            case .boolean(let flag):
                output += flag ? "true" : "false"
            case .null:
                output += "null"
            }
        }
    }
}
