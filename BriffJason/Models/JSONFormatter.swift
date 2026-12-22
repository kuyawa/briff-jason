import Foundation

/// The two indentation widths the Format control cycles between. The value
/// describes the width most recently applied (or the 2-space starting point);
/// the control's label and chevron describe the width the next press will use.
enum JSONIndentation: Int, CaseIterable, Sendable {
    case two = 2
    case four = 4

    var next: JSONIndentation {
        switch self {
        case .two: .four
        case .four: .two
        }
    }

    /// The action the control will perform on its next press.
    var actionTitle: String {
        "Format with \(next.rawValue) spaces"
    }

    var currentTitle: String {
        "\(rawValue) spaces"
    }

    /// A single chevron only: right for 4 spaces, left for 2 spaces.
    var nextSymbolName: String {
        next == .four ? "chevron.right" : "chevron.left"
    }
}

/// Deterministic pretty-printing for the ordered syntax tree. Formatting is
/// data-preserving: it re-encodes strings and emits number lexemes unchanged.
enum JSONFormatter {
    static func format(_ source: String, indentation: JSONIndentation) throws -> String {
        let value = try JSONParser.parse(source)
        return prettyPrinted(value, indentWidth: indentation.rawValue) + "\n"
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
}
