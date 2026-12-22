import XCTest
@testable import BriffJason

final class JSONFormatterTests: XCTestCase {
    func testFormattingMinifiedObjectWithTwoSpaces() throws {
        let source = #"{"name":"Ada","skills":["Swift","JSON"],"active":true,"nothing":null}"#
        let expected = """
        {
          "name": "Ada",
          "skills": [
            "Swift",
            "JSON"
          ],
          "active": true,
          "nothing": null
        }

        """
        XCTAssertEqual(try JSONFormatter.format(source, indentation: .two), expected)
    }

    func testTwoAndFourSpaceRoundTripsPreserveTheExactAST() throws {
        let source = #"{"a":1,"b":[true,null,{"c":"x\ny"}],"emptyObject":{},"emptyArray":[]}"#
        let original = try JSONParser.parse(source)

        let two = try JSONFormatter.format(source, indentation: .two)
        XCTAssertEqual(try JSONParser.parse(two), original)
        XCTAssertTrue(two.contains("\n  \"a\": 1"))
        XCTAssertTrue(two.contains("\n      \"c\": \"x\\ny\""))

        let four = try JSONFormatter.format(two, indentation: .four)
        XCTAssertEqual(try JSONParser.parse(four), original)
        XCTAssertTrue(four.contains("\n    \"a\": 1"))
        XCTAssertTrue(four.contains("\n            \"c\": \"x\\ny\""))
        XCTAssertFalse(four.contains("\n  \"a\": 1"))

        let backToTwo = try JSONFormatter.format(four, indentation: .two)
        XCTAssertEqual(backToTwo, two)
        XCTAssertEqual(try JSONParser.parse(backToTwo), original)
    }

    func testFormattingPreservesMemberAndArrayOrderIncludingDuplicateKeys() throws {
        let source = #"{"z":1,"a":[3,2,1],"z":3,"b":{"y":true,"x":false}}"#
        let value = try JSONParser.parse(source)
        let formatted = try JSONFormatter.format(source, indentation: .two)

        guard case .object(let members) = value else { return XCTFail("Expected object") }
        XCTAssertEqual(members.map(\.key), ["z", "a", "z", "b"])
        XCTAssertEqual(try JSONParser.parse(formatted), value)

        let lines = formatted.split(separator: "\n").map(String.init)
        XCTAssertEqual(lines.filter { $0.contains("\"z\":") }.count, 2)
        XCTAssertLessThan(
            try XCTUnwrap(lines.firstIndex { $0.contains("\"y\":") }),
            try XCTUnwrap(lines.firstIndex { $0.contains("\"x\":") })
        )
    }

    func testFormattingPreservesNumberLexemesExactly() throws {
        let source = #"{"scale":1.2300,"negativeZero":-0,"exponent":1e+03,"precise":90071992547409931234567890,"tiny":6.62607015e-34,"fraction":0.100}"#
        let formatted = try JSONFormatter.format(source, indentation: .two)
        XCTAssertTrue(formatted.contains(#""scale": 1.2300"#))
        XCTAssertTrue(formatted.contains(#""negativeZero": -0"#))
        XCTAssertTrue(formatted.contains(#""exponent": 1e+03"#))
        XCTAssertTrue(formatted.contains(#""precise": 90071992547409931234567890"#))
        XCTAssertTrue(formatted.contains(#""tiny": 6.62607015e-34"#))
        XCTAssertTrue(formatted.contains(#""fraction": 0.100"#))
        XCTAssertEqual(try JSONParser.parse(formatted), try JSONParser.parse(source))
    }

    func testFormattingReencodesStringsWithoutChangingTheirValues() throws {
        let source = #"{"solidus":"a\/b","escapes":"\u0041\n\"quoted\"\\","unicode":"Café 🚀","control":"\u0001"}"#
        let original = try JSONParser.parse(source)
        let formatted = try JSONFormatter.format(source, indentation: .two)

        XCTAssertTrue(formatted.contains(#""solidus": "a/b""#))
        XCTAssertTrue(formatted.contains(#""escapes": "A\n\"quoted\"\\""#))
        XCTAssertTrue(formatted.contains(#""control": "\u0001""#))
        XCTAssertTrue(formatted.contains("Café 🚀"))
        XCTAssertEqual(try JSONParser.parse(formatted), original)
    }

    func testEmptyContainersAndRootScalarsFormat() throws {
        XCTAssertEqual(try JSONFormatter.format("{}", indentation: .two), "{}\n")
        XCTAssertEqual(try JSONFormatter.format(" [ ] ", indentation: .four), "[]\n")
        XCTAssertEqual(try JSONFormatter.format(#""hello""#, indentation: .two), "\"hello\"\n")
        XCTAssertEqual(try JSONFormatter.format("-12.50e+2", indentation: .two), "-12.50e+2\n")
        XCTAssertEqual(try JSONFormatter.format("true", indentation: .two), "true\n")
        XCTAssertEqual(try JSONFormatter.format("null", indentation: .two), "null\n")
        XCTAssertEqual(
            JSONFormatter.prettyPrinted(.object([JSONMember(key: "a", value: .number("1"))]),
                                         indentWidth: 4),
            "{\n    \"a\": 1\n}"
        )
    }

    func testInvalidSourcesAreRejectedByTheFormatter() {
        XCTAssertThrowsError(try JSONFormatter.format(#"{"a":}"#, indentation: .two)) { error in
            guard let parseError = error as? JSONParseError else {
                return XCTFail("Expected a JSONParseError, got \(error)")
            }
            XCTAssertEqual(parseError.line, 1)
            XCTAssertEqual(parseError.column, 6)
        }
        XCTAssertThrowsError(try JSONFormatter.format("[] trailing", indentation: .four))
    }

    func testCompactFormattingIsSingleLineAndPreservesData() throws {
        let source = """
        {
          "name": "Ada Lovelace",
          "skills": ["Swift", "JSON"],
          "numbers": [1.2300, -0, 1e+03],
          "note": "Keep these spaces",
          "nothing": null
        }

        """
        let expected = #"{"name":"Ada Lovelace","skills":["Swift","JSON"],"numbers":[1.2300,-0,1e+03],"note":"Keep these spaces","nothing":null}"#

        let compact = try JSONFormatter.format(source, indentation: .compact)
        XCTAssertEqual(compact, expected)
        XCTAssertFalse(compact.contains("\n"))
        XCTAssertFalse(compact.contains("\r"))
        XCTAssertEqual(try JSONParser.parse(compact), try JSONParser.parse(source))
        XCTAssertEqual(
            try JSONFormatter.format(compact, indentation: .four),
            try JSONFormatter.format(source, indentation: .four)
        )
    }

    func testThreeStateControlUsesDashAndSingleChevronsForTheNextAction() {
        XCTAssertEqual(JSONIndentation.compact.rawValue, 0)
        XCTAssertEqual(JSONIndentation.compact.next, .four)
        XCTAssertEqual(JSONIndentation.compact.actionTitle, "Minify to one line")
        XCTAssertEqual(JSONIndentation.compact.symbolName, "minus")
        XCTAssertEqual(JSONIndentation.compact.currentTitle, "single line")

        XCTAssertEqual(JSONIndentation.four.rawValue, 4)
        XCTAssertEqual(JSONIndentation.four.next, .two)
        XCTAssertEqual(JSONIndentation.four.next.actionTitle, "Format with 2 spaces")
        XCTAssertEqual(JSONIndentation.four.next.symbolName, "chevron.left")
        XCTAssertEqual(JSONIndentation.four.next.currentTitle, "2 spaces")

        XCTAssertEqual(JSONIndentation.two.rawValue, 2)
        XCTAssertEqual(JSONIndentation.two.next, .compact)
        XCTAssertEqual(JSONIndentation.two.next.actionTitle, "Minify to one line")
        XCTAssertEqual(JSONIndentation.two.next.symbolName, "minus")
        XCTAssertEqual(JSONIndentation.two.next.currentTitle, "single line")

        // compact → 4 spaces → 2 spaces → compact
        XCTAssertEqual(JSONIndentation.compact.next.next.next, .compact)
        XCTAssertEqual(Set(JSONIndentation.allCases.map(\.symbolName)),
                       ["minus", "chevron.left", "chevron.right"])
        XCTAssertFalse(JSONIndentation.allCases.contains { $0.symbolName.contains(".2") })
        XCTAssertFalse(JSONIndentation.allCases.contains { $0.symbolName.contains("double") })
    }
}
