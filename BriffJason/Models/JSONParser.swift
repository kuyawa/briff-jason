import Foundation

/// A strict, ordered JSON syntax tree.
///
/// Objects keep their members as an array, including duplicate keys, so parsing
/// and formatting never depend on a dictionary. Numbers are stored as their
/// original source text rather than a floating-point value, which preserves
/// precision, scale, and spellings such as `1e+03`.
indirect enum JSONValue: Equatable, Sendable {
    case object([JSONMember])
    case array([JSONValue])
    case string(String)
    case number(String)
    case boolean(Bool)
    case null

    var kind: JSONKind {
        switch self {
        case .object: .object
        case .array: .array
        case .string: .string
        case .number: .number
        case .boolean: .boolean
        case .null: .null
        }
    }

    var children: [(label: String, value: JSONValue)] {
        switch self {
        case .object(let members):
            members.map { (label: $0.key, value: $0.value) }
        case .array(let items):
            items.enumerated().map { (label: String($0.offset), value: $0.element) }
        case .string, .number, .boolean, .null:
            []
        }
    }
}

struct JSONMember: Equatable, Sendable {
    let key: String
    let value: JSONValue
}

enum JSONKind: String, Hashable, Sendable {
    case object
    case array
    case string
    case number
    case boolean
    case null

    var displayName: String {
        switch self {
        case .object: "Object"
        case .array: "Array"
        case .string: "String"
        case .number: "Number"
        case .boolean: "Boolean"
        case .null: "Null"
        }
    }

    var isContainer: Bool {
        self == .object || self == .array
    }
}

struct JSONParseError: Error, Equatable, Sendable, LocalizedError {
    let line: Int
    let column: Int
    let reason: String

    /// The compact message shown beside the editor's save indicator.
    var diagnostic: String {
        "Line \(line), column \(column) — \(reason)"
    }

    var errorDescription: String? { diagnostic }
}

/// RFC 8259 JSON without the extensions some editors accept: no comments, no
/// trailing commas, no single-quoted strings, and nothing after the root value.
/// Top-level scalars are valid JSON values.
enum JSONParser {
    static let maximumNestingDepth = 512

    static func parse(_ source: String) throws -> JSONValue {
        var scanner = JSONScanner(source)
        let value = try parseValue(&scanner, depth: 0)
        scanner.skipWhitespace()
        if scanner.peek() != nil {
            throw scanner.error("unexpected content after the top-level value")
        }
        return value
    }

    static func validate(_ source: String) -> JSONParseError? {
        do {
            _ = try parse(source)
            return nil
        } catch let error as JSONParseError {
            return error
        } catch {
            return JSONParseError(line: 1, column: 1, reason: "invalid JSON")
        }
    }

    private static func parseValue(
        _ scanner: inout JSONScanner,
        depth: Int
    ) throws -> JSONValue {
        scanner.skipWhitespace()
        guard let scalar = scanner.peek() else {
            throw scanner.error("expected a JSON value")
        }

        switch scalar.value {
        case 0x7B: // {
            return try parseObject(&scanner, depth: depth)
        case 0x5B: // [
            return try parseArray(&scanner, depth: depth)
        case 0x22: // "
            return .string(try parseString(&scanner))
        case 0x74: // t
            try parseLiteral("true", in: &scanner)
            return .boolean(true)
        case 0x66: // f
            try parseLiteral("false", in: &scanner)
            return .boolean(false)
        case 0x6E: // n
            try parseLiteral("null", in: &scanner)
            return .null
        case 0x2D, 0x30...0x39: // - or digit
            return .number(try parseNumber(&scanner))
        default:
            throw scanner.error("unexpected character \(quoted(scalar))")
        }
    }

    private static func parseObject(
        _ scanner: inout JSONScanner,
        depth: Int
    ) throws -> JSONValue {
        try guardNesting(depth, in: &scanner)
        scanner.advance() // {
        scanner.skipWhitespace()
        if scanner.peek()?.value == 0x7D { // }
            scanner.advance()
            return .object([])
        }

        var members: [JSONMember] = []
        while true {
            scanner.skipWhitespace()
            guard let scalar = scanner.peek() else {
                throw scanner.error("expected a property name before end of input")
            }
            if scalar.value == 0x7D {
                throw scanner.error("trailing comma before '}'")
            }
            guard scalar.value == 0x22 else {
                throw scanner.error("expected a property name enclosed in double quotes")
            }
            let key = try parseString(&scanner)

            scanner.skipWhitespace()
            guard scanner.peek()?.value == 0x3A else { // :
                throw scanner.error("expected ':' after property name")
            }
            scanner.advance()

            let value = try parseValue(&scanner, depth: depth + 1)
            members.append(JSONMember(key: key, value: value))

            scanner.skipWhitespace()
            guard let separator = scanner.peek() else {
                throw scanner.error("expected ',' or '}' to close the object")
            }
            if separator.value == 0x2C { // ,
                scanner.advance()
                scanner.skipWhitespace()
                if scanner.peek()?.value == 0x7D {
                    throw scanner.error("trailing comma before '}'")
                }
                continue
            }
            if separator.value == 0x7D {
                scanner.advance()
                return .object(members)
            }
            throw scanner.error("expected ',' or '}' after the object member")
        }
    }

    private static func parseArray(
        _ scanner: inout JSONScanner,
        depth: Int
    ) throws -> JSONValue {
        try guardNesting(depth, in: &scanner)
        scanner.advance() // [
        scanner.skipWhitespace()
        if scanner.peek()?.value == 0x5D { // ]
            scanner.advance()
            return .array([])
        }

        var items: [JSONValue] = []
        while true {
            items.append(try parseValue(&scanner, depth: depth + 1))
            scanner.skipWhitespace()
            guard let separator = scanner.peek() else {
                throw scanner.error("expected ',' or ']' to close the array")
            }
            if separator.value == 0x2C { // ,
                scanner.advance()
                scanner.skipWhitespace()
                if scanner.peek()?.value == 0x5D {
                    throw scanner.error("trailing comma before ']'")
                }
                continue
            }
            if separator.value == 0x5D {
                scanner.advance()
                return .array(items)
            }
            throw scanner.error("expected ',' or ']' after the array element")
        }
    }

    private static func parseString(_ scanner: inout JSONScanner) throws -> String {
        scanner.advance() // opening quote
        var result = String.UnicodeScalarView()

        while true {
            guard let scalar = scanner.peek() else {
                throw scanner.error("unterminated string")
            }
            if scalar.value == 0x22 { // closing quote
                scanner.advance()
                return String(result)
            }
            if scalar.value == 0x5C { // backslash
                let escapeStart = scanner.position
                scanner.advance()
                guard let escape = scanner.peek() else {
                    throw scanner.error("unterminated escape sequence")
                }

                switch escape.value {
                case 0x22: result.append("\"")
                case 0x5C: result.append("\\")
                case 0x2F: result.append("/")
                case 0x62: result.append("\u{08}")
                case 0x66: result.append("\u{0C}")
                case 0x6E: result.append("\n")
                case 0x72: result.append("\r")
                case 0x74: result.append("\t")
                case 0x75: // u
                    scanner.advance() // u
                    let code = try parseHexQuad(&scanner)
                    if (0xD800...0xDBFF).contains(code) {
                        guard scanner.peek()?.value == 0x5C,
                              scanner.peek(1)?.value == 0x75 else {
                            throw scanner.error(
                                "high surrogate must be followed by a low surrogate",
                                at: escapeStart
                            )
                        }
                        scanner.advance() // backslash
                        scanner.advance() // u
                        let low = try parseHexQuad(&scanner)
                        guard (0xDC00...0xDFFF).contains(low) else {
                            throw scanner.error(
                                "high surrogate must be followed by a low surrogate",
                                at: escapeStart
                            )
                        }
                        let value = 0x10000
                            + ((UInt32(code) - 0xD800) << 10)
                            + (UInt32(low) - 0xDC00)
                        guard let decoded = Unicode.Scalar(value) else {
                            throw scanner.error("invalid Unicode escape", at: escapeStart)
                        }
                        result.append(decoded)
                        continue
                    }
                    if (0xDC00...0xDFFF).contains(code) {
                        throw scanner.error("unpaired low surrogate in Unicode escape",
                                           at: escapeStart)
                    }
                    guard let decoded = Unicode.Scalar(UInt32(code)) else {
                        throw scanner.error("invalid Unicode escape", at: escapeStart)
                    }
                    result.append(decoded)
                    continue
                default:
                    throw scanner.error(
                        "invalid escape sequence \\\(String(escape))",
                        at: escapeStart
                    )
                }
                scanner.advance()
                continue
            }

            if scalar.value < 0x20 {
                throw scanner.error("unescaped control character in string")
            }
            result.append(scalar)
            scanner.advance()
        }
    }

    private static func parseHexQuad(
        _ scanner: inout JSONScanner
    ) throws -> UInt16 {
        var value: UInt16 = 0
        for _ in 0..<4 {
            guard let scalar = scanner.peek(), let digit = hexValue(scalar) else {
                throw scanner.error("expected four hexadecimal digits in Unicode escape")
            }
            value = value * 16 + digit
            scanner.advance()
        }
        return value
    }

    private static func hexValue(_ scalar: Unicode.Scalar) -> UInt16? {
        switch scalar.value {
        case 0x30...0x39: UInt16(scalar.value - 0x30)
        case 0x41...0x46: UInt16(scalar.value - 0x41 + 10)
        case 0x61...0x66: UInt16(scalar.value - 0x61 + 10)
        default: nil
        }
    }

    private static func parseLiteral(
        _ literal: String,
        in scanner: inout JSONScanner
    ) throws {
        for expected in literal.unicodeScalars {
            guard let scalar = scanner.peek() else {
                throw scanner.error("expected '\(literal)'")
            }
            guard scalar.value == expected.value else {
                throw scanner.error("expected '\(literal)'")
            }
            scanner.advance()
        }
    }

    private static func parseNumber(_ scanner: inout JSONScanner) throws -> String {
        let start = scanner.index

        if scanner.peek()?.value == 0x2D { // -
            scanner.advance()
            guard let next = scanner.peek(), isDigit(next) else {
                throw scanner.error("expected a digit after '-'")
            }
        }

        guard let first = scanner.peek() else {
            throw scanner.error("expected a digit")
        }
        if first.value == 0x30 {
            scanner.advance()
            if let next = scanner.peek(), isDigit(next) {
                throw scanner.error("leading zeros are not allowed in numbers")
            }
        } else if (0x31...0x39).contains(first.value) {
            scanner.advance()
            while let next = scanner.peek(), isDigit(next) {
                scanner.advance()
            }
        } else {
            throw scanner.error("expected a digit")
        }

        if scanner.peek()?.value == 0x2E { // .
            scanner.advance()
            guard let next = scanner.peek(), isDigit(next) else {
                throw scanner.error("expected a digit after the decimal point")
            }
            while let digit = scanner.peek(), isDigit(digit) {
                scanner.advance()
            }
        }

        if let exponent = scanner.peek(), (exponent.value == 0x65 || exponent.value == 0x45) {
            scanner.advance()
            if let sign = scanner.peek(), sign.value == 0x2B || sign.value == 0x2D {
                scanner.advance()
            }
            guard let next = scanner.peek(), isDigit(next) else {
                throw scanner.error("expected a digit in the exponent")
            }
            while let digit = scanner.peek(), isDigit(digit) {
                scanner.advance()
            }
        }

        return scanner.text(from: start, to: scanner.index)
    }

    private static func isDigit(_ scalar: Unicode.Scalar) -> Bool {
        (0x30...0x39).contains(scalar.value)
    }

    private static func guardNesting(
        _ depth: Int,
        in scanner: inout JSONScanner
    ) throws {
        if depth > maximumNestingDepth {
            throw scanner.error("maximum nesting depth of \(maximumNestingDepth) exceeded")
        }
    }

    private static func quoted(_ scalar: Unicode.Scalar) -> String {
        switch scalar.value {
        case 0x0A: "'\\n'"
        case 0x0D: "'\\r'"
        case 0x09: "'\\t'"
        default: "'\(String(scalar))'"
        }
    }

}

/// Scalar-based cursor with one-based lines and columns. CRLF counts as one
/// line break so diagnostics match what a text editor shows.
private struct JSONScanner {
    let scalars: [Unicode.Scalar]
    var index = 0
    var line = 1
    var column = 1

    init(_ source: String) {
        scalars = Array(source.unicodeScalars)
    }

    var position: (line: Int, column: Int) { (line, column) }

    func peek(_ offset: Int = 0) -> Unicode.Scalar? {
        let target = index + offset
        guard target < scalars.count else { return nil }
        return scalars[target]
    }

    mutating func advance() {
        guard index < scalars.count else { return }
        let scalar = scalars[index]
        if scalar.value == 0x0D { // CR, optionally part of CRLF
            index += 1
            if index < scalars.count, scalars[index].value == 0x0A {
                index += 1
            }
            line += 1
            column = 1
        } else if scalar.value == 0x0A {
            index += 1
            line += 1
            column = 1
        } else {
            index += 1
            column += 1
        }
    }

    mutating func skipWhitespace() {
        while let scalar = peek(),
              scalar.value == 0x20 || scalar.value == 0x09
                || scalar.value == 0x0A || scalar.value == 0x0D {
            advance()
        }
    }

    func error(_ reason: String) -> JSONParseError {
        JSONParseError(line: line, column: column, reason: reason)
    }

    func error(_ reason: String, at position: (line: Int, column: Int)) -> JSONParseError {
        JSONParseError(line: position.line, column: position.column, reason: reason)
    }

    func text(from start: Int, to end: Int) -> String {
        guard start < end, start >= 0, end <= scalars.count else { return "" }
        return String(String.UnicodeScalarView(scalars[start..<end]))
    }
}
