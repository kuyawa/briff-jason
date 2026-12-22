import XCTest
@testable import BriffJason

final class JSONParserTests: XCTestCase {
    private func parseError(
        _ source: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> JSONParseError {
        do {
            _ = try JSONParser.parse(source)
            XCTFail("Expected JSON parsing to fail", file: file, line: line)
        } catch let error as JSONParseError {
            return error
        } catch {
            XCTFail("Unexpected error type: \(error)", file: file, line: line)
        }
        return JSONParseError(line: 0, column: 0, reason: "")
    }

    func testParsesEveryJSONValueKindInSourceOrder() throws {
        let source = #"""
        {
          "name": "Briff Jason",
          "count": 3,
          "ratio": 1.5,
          "active": true,
          "nothing": null,
          "items": [1, "two", false, {}, []],
          "empty": []
        }
        """#
        let value = try JSONParser.parse(source)
        guard case .object(let members) = value else {
            return XCTFail("The root should be an object")
        }
        XCTAssertEqual(
            members.map(\.key),
            ["name", "count", "ratio", "active", "nothing", "items", "empty"]
        )
        XCTAssertEqual(members[0].value, .string("Briff Jason"))
        XCTAssertEqual(members[1].value, .number("3"))
        XCTAssertEqual(members[2].value, .number("1.5"))
        XCTAssertEqual(members[3].value, .boolean(true))
        XCTAssertEqual(members[4].value, .null)
        XCTAssertEqual(
            members[5].value,
            .array([.number("1"), .string("two"), .boolean(false), .object([]), .array([])])
        )
        XCTAssertEqual(members[6].value, .array([]))
    }

    func testTopLevelScalarsAreValidJSONValues() throws {
        XCTAssertEqual(try JSONParser.parse(#""hello""#), .string("hello"))
        XCTAssertEqual(try JSONParser.parse("  -12.50e+2 \n"), .number("-12.50e+2"))
        XCTAssertEqual(try JSONParser.parse("true"), .boolean(true))
        XCTAssertEqual(try JSONParser.parse("false"), .boolean(false))
        XCTAssertEqual(try JSONParser.parse("null"), .null)
        XCTAssertEqual(try JSONParser.parse(#"{"empty": {}}"#), .object([
            JSONMember(key: "empty", value: .object([]))
        ]))
    }

    func testStringsDecodeAllEscapesUnicodeAndSurrogatePairs() throws {
        let source = #"""
        ["quote: \"", "slash: \\", "solidus: \/", "bs: \b", "ff: \f", "nl: \n", "cr: \r", "tab: \t", "A: \u0041", "rocket: \uD83D\uDE80", "café"]
        """#
        guard case .array(let values) = try JSONParser.parse(source) else {
            return XCTFail("Expected an array")
        }
        XCTAssertEqual(values, [
            .string("quote: \""),
            .string("slash: \\"),
            .string("solidus: /"),
            .string("bs: \u{08}"),
            .string("ff: \u{0C}"),
            .string("nl: \n"),
            .string("cr: \r"),
            .string("tab: \t"),
            .string("A: A"),
            .string("rocket: \u{1F680}"),
            .string("café"),
        ])
    }

    func testInvalidEscapesControlCharactersAndSurrogatesHavePreciseErrors() {
        let badEscape = parseError(#""bad \q""#)
        XCTAssertEqual(badEscape.line, 1)
        XCTAssertEqual(badEscape.column, 6)
        XCTAssertTrue(badEscape.reason.contains("invalid escape"))

        let control = parseError("\"line\nbreak\"")
        XCTAssertEqual(control.line, 1)
        XCTAssertEqual(control.column, 6)
        XCTAssertEqual(control.reason, "unescaped control character in string")

        let loneLow = parseError(#""\uDC00""#)
        XCTAssertEqual(loneLow.line, 1)
        XCTAssertEqual(loneLow.column, 2)
        XCTAssertTrue(loneLow.reason.contains("unpaired low surrogate"))

        let highWithoutLow = parseError(#""\uD83D""#)
        XCTAssertEqual(highWithoutLow.line, 1)
        XCTAssertEqual(highWithoutLow.column, 2)
        XCTAssertTrue(highWithoutLow.reason.contains("high surrogate"))

        let shortHex = parseError(#""\u12G4""#)
        XCTAssertEqual(shortHex.column, 6)
        XCTAssertTrue(shortHex.reason.contains("hexadecimal"))

        let unterminated = parseError(#""never closes"#)
        XCTAssertEqual(unterminated.line, 1)
        XCTAssertEqual(unterminated.column, 14)
        XCTAssertEqual(unterminated.reason, "unterminated string")
    }

    func testStrictSyntaxRejectsCommentsTrailingCommasAndExtraContent() {
        let cases: [(String, Int, Int, String)] = [
            ("", 1, 1, "expected a JSON value"),
            ("   \n\t", 2, 2, "expected a JSON value"),
            ("{\"a\":1,}", 1, 8, "trailing comma before '}'"),
            ("[1,2,]", 1, 6, "trailing comma before ']'"),
            ("{\"a\":1 // comment\n}", 1, 8, "expected ',' or '}'"),
            ("{/* comment */\"a\":1}", 1, 2, "property name"),
            ("{'a':1}", 1, 2, "property name"),
            ("[1] [2]", 1, 5, "unexpected content after the top-level value"),
            ("{\"a\":01}", 1, 7, "leading zeros"),
            ("[NaN]", 1, 2, "unexpected character 'N'"),
            ("[+1]", 1, 2, "unexpected character '+'"),
            ("[1.]", 1, 4, "decimal point"),
            ("[1e]", 1, 4, "exponent"),
            ("[1 2]", 1, 4, "expected ',' or ']'"),
            ("{\"a\" 1}", 1, 6, "expected ':' after property name"),
            ("{\"a\":1 \"b\":2}", 1, 8, "expected ',' or '}'"),
        ]

        for (source, line, column, reasonFragment) in cases {
            let error = parseError(source)
            XCTAssertEqual(error.line, line, "line for \(source)")
            XCTAssertEqual(error.column, column, "column for \(source)")
            XCTAssertTrue(
                error.reason.localizedCaseInsensitiveContains(reasonFragment),
                "Expected “\(reasonFragment)” in “\(error.reason)” for \(source)"
            )
        }
    }

    func testErrorLocationTracksLinesAndCRLF() {
        let missingValue = parseError("{\r\n  \"a\": 1,\r\n  \"b\": \r\n}")
        XCTAssertEqual(missingValue.line, 4)
        XCTAssertEqual(missingValue.column, 1)
        XCTAssertEqual(missingValue.reason, "unexpected character '}'")

        let missingComma = parseError("{\n  \"a\": 1\n  \"b\": 2\n}")
        XCTAssertEqual(missingComma.line, 3)
        XCTAssertEqual(missingComma.column, 3)
        XCTAssertTrue(missingComma.reason.contains("expected ',' or '}'"))

        let diagnostic = parseError("[\n  1,\n  2\n  3\n]")
        XCTAssertEqual(diagnostic.diagnostic, "Line 4, column 3 — expected ',' or ']' after the array element")
    }

    func testDuplicateKeysAndInputOrderArePreserved() throws {
        let value = try JSONParser.parse(#"{"z":1,"a":2,"z":3}"#)
        guard case .object(let members) = value else {
            return XCTFail("Expected an object")
        }
        XCTAssertEqual(members.map(\.key), ["z", "a", "z"])
        XCTAssertEqual(members.map(\.value), [.number("1"), .number("2"), .number("3")])
    }

    func testNumberLexemesAreNotConvertedThroughFloatingPoint() throws {
        let source = #"[1.2300, -0, 1e+03, 90071992547409931234567890, 6.62607015e-34, 0.100, 42]"#
        let value = try JSONParser.parse(source)
        guard case .array(let numbers) = value else {
            return XCTFail("Expected an array")
        }
        XCTAssertEqual(numbers.map { value -> String? in
            guard case .number(let lexeme) = value else { return nil }
            return lexeme
        }, ["1.2300", "-0", "1e+03", "90071992547409931234567890", "6.62607015e-34", "0.100", "42"])
    }

    func testValidateReturnsTheSameDiagnosticAsParse() throws {
        XCTAssertNil(JSONParser.validate(#"{"ok": [true, null, "value"]}"#))
        let source = "{\n  \"a\": 1,\n  \"b\": missing\n}"
        let validation = JSONParser.validate(source)
        let thrown = parseError(source)
        XCTAssertEqual(validation, thrown)
        XCTAssertEqual(validation?.line, 3)
        XCTAssertEqual(validation?.column, 8)
        XCTAssertEqual(validation?.reason, "unexpected character 'm'")
    }

    func testExcessiveNestingIsReportedInsteadOfCrashing() {
        let source = String(repeating: "[", count: JSONParser.maximumNestingDepth + 2)
            + String(repeating: "]", count: JSONParser.maximumNestingDepth + 2)
        let error = parseError(source)
        XCTAssertTrue(error.reason.contains("maximum nesting depth"))
    }
}
