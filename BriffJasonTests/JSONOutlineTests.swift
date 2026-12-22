import XCTest
@testable import BriffJason

final class JSONOutlineTests: XCTestCase {
    private let objectSource = """
    {
      "name": "Briff Jason",
      "features": ["tree", "editing", "validation"],
      "active": true,
      "nothing": null
    }
    """

    func testOutlineSummarizesRootAndKeepsPreviewLightweight() throws {
        let analysis = JSONAnalysis.make(source: objectSource, fallbackTitle: "Fallback")
        let outline = analysis.outline

        XCTAssertTrue(analysis.isValid)
        XCTAssertNotNil(analysis.value)
        XCTAssertNil(analysis.error)
        XCTAssertEqual(outline.title, "Fallback")
        XCTAssertTrue(outline.isValid)
        XCTAssertEqual(outline.rootKind, .object)
        XCTAssertEqual(outline.childCount, 4)
        XCTAssertEqual(outline.structureSummary, "Object · 4 members")
        XCTAssertEqual(outline.characterCount, objectSource.count)
        XCTAssertNil(outline.errorMessage)
        XCTAssertEqual(outline.lines.count, JSONOutline.maxLines)

        let first = try XCTUnwrap(outline.lines.first)
        XCTAssertEqual(first.kind, .string)
        XCTAssertEqual(first.depth, 0)
        XCTAssertEqual(first.label, "name")
        XCTAssertEqual(first.text, "Briff Jason")

        let second = outline.lines[1]
        XCTAssertEqual(second.kind, .array)
        XCTAssertEqual(second.label, "features")
        XCTAssertEqual(second.text, "Array · 3 items")

        XCTAssertEqual(outline.lines[2].depth, 1)
        XCTAssertEqual(outline.lines[2].label, "0")
        XCTAssertEqual(outline.lines[2].text, "tree")

        XCTAssertTrue(outline.searchableText.contains("features"))
        XCTAssertTrue(outline.searchableText.contains("Briff Jason"))
        XCTAssertTrue(outline.searchableText.contains("Array · 3 items"))
    }

    func testOutlineSummarizesArraysAndScalarRoots() {
        let array = JSONAnalysis.make(source: #"[1,2,3]"#, fallbackTitle: "Numbers").outline
        XCTAssertEqual(array.rootKind, .array)
        XCTAssertEqual(array.childCount, 3)
        XCTAssertEqual(array.structureSummary, "Array · 3 items")
        XCTAssertEqual(array.lines.first?.label, "0")
        XCTAssertEqual(array.lines.first?.text, "1")

        let scalar = JSONAnalysis.make(source: #""hello""#, fallbackTitle: "Text").outline
        XCTAssertEqual(scalar.rootKind, .string)
        XCTAssertNil(scalar.childCount)
        XCTAssertEqual(scalar.structureSummary, "String")
        XCTAssertEqual(scalar.lines.count, 1)
        XCTAssertNil(scalar.lines[0].label)
        XCTAssertEqual(scalar.lines[0].text, "hello")

        let emptyObject = JSONAnalysis.make(source: "{}", fallbackTitle: "Empty").outline
        XCTAssertEqual(emptyObject.rootKind, .object)
        XCTAssertEqual(emptyObject.childCount, 0)
        XCTAssertEqual(emptyObject.structureSummary, "Empty object")
        XCTAssertTrue(emptyObject.lines.isEmpty)

        let emptyArray = JSONAnalysis.make(source: "[]", fallbackTitle: "Empty").outline
        XCTAssertEqual(emptyArray.structureSummary, "Empty array")
    }

    func testInvalidSourceProducesAQuietInvalidOutlineWithLocation() throws {
        let analysis = JSONAnalysis.make(
            source: "{\n  \"a\": 1,\n}",
            fallbackTitle: "Broken"
        )
        let outline = analysis.outline

        XCTAssertFalse(analysis.isValid)
        XCTAssertNil(analysis.value)
        XCTAssertEqual(outline.rootKind, .invalid)
        XCTAssertFalse(outline.isValid)
        XCTAssertNil(outline.childCount)
        XCTAssertTrue(outline.lines.isEmpty)
        XCTAssertEqual(outline.structureSummary, "Invalid JSON")
        XCTAssertEqual(outline.title, "Broken")
        XCTAssertEqual(outline.errorLine, 3)
        XCTAssertEqual(outline.errorColumn, 1)
        XCTAssertEqual(outline.errorMessage, "trailing comma before '}'")
        XCTAssertEqual(analysis.error?.diagnostic, "Line 3, column 1 — trailing comma before '}'")
        XCTAssertTrue(outline.searchableText.contains("Invalid JSON"))
    }

    func testEmptyDocumentIsInvalidAtTheFirstPosition() {
        let analysis = JSONAnalysis.make(source: "", fallbackTitle: "Empty file")
        XCTAssertNil(analysis.value)
        XCTAssertEqual(analysis.error?.line, 1)
        XCTAssertEqual(analysis.error?.column, 1)
        XCTAssertEqual(analysis.outline.errorMessage, "expected a JSON value")
    }

    func testVeryLongPreviewLinesAreShortened() {
        let source = "\"" + String(repeating: "a", count: 400) + "\""
        let outline = JSONAnalysis.make(source: source, fallbackTitle: "Long").outline
        let text = outline.lines.first?.text ?? ""
        XCTAssertLessThanOrEqual(text.count, JSONOutline.maxLineLength)
        XCTAssertTrue(text.hasSuffix("…"))
    }

    func testReadableTitleFromFileName() {
        XCTAssertEqual(ReadableTitle.from(fileName: "my-first_note.json"), "My first note")
        XCTAssertEqual(ReadableTitle.from(fileName: "README.json"), "README")
        XCTAssertEqual(ReadableTitle.from(fileName: "a.json"), "A")
    }

    func testTreeRowsIncludeEveryNodeAndAllContainersStartExpanded() throws {
        let value = try JSONParser.parse(objectSource)
        let rows = JSONTreeOutline.rows(for: value)

        XCTAssertEqual(rows.count, 8)
        XCTAssertEqual(rows[0].path, .root)
        XCTAssertEqual(rows[0].label, "Root object")
        XCTAssertEqual(rows[0].kind, .object)
        XCTAssertEqual(rows[0].childCount, 4)
        XCTAssertTrue(rows[0].isExpanded)
        XCTAssertTrue(rows.filter(\.isContainer).allSatisfy(\.isExpanded))
        XCTAssertEqual(rows.filter(\.isContainer).count, 2)
        XCTAssertEqual(rows.map(\.label), [
            "Root object", "name", "features", "0", "1", "2", "active", "nothing",
        ])
        XCTAssertEqual(rows.map(\.depth), [0, 1, 1, 2, 2, 2, 1, 1])
        XCTAssertEqual(rows[1].labelKind, .key)
        XCTAssertEqual(rows[3].labelKind, .index)
        XCTAssertEqual(rows[1].scalarText, "Briff Jason")
        XCTAssertNil(rows[1].childCount)
        XCTAssertFalse(rows[1].isExpanded)
    }

    func testCollapsingAContainerHidesOnlyItsDescendantsAndReexpandRestoresAllRows() throws {
        let value = try JSONParser.parse(objectSource)
        let features = JSONPath.root.appending(1)
        let collapsed = JSONTreeOutline.rows(for: value, collapsed: [features])

        XCTAssertEqual(collapsed.count, 5)
        XCTAssertEqual(collapsed.map(\.label), ["Root object", "name", "features", "active", "nothing"])
        XCTAssertEqual(collapsed.first { $0.path == features }?.isExpanded, false)
        XCTAssertFalse(collapsed.contains { $0.path.components.starts(with: [1, 0]) })

        let rootCollapsed = JSONTreeOutline.rows(for: value, collapsed: [.root])
        XCTAssertEqual(rootCollapsed.count, 1)
        XCTAssertEqual(rootCollapsed[0].label, "Root object")
        XCTAssertFalse(rootCollapsed[0].isExpanded)

        XCTAssertEqual(JSONTreeOutline.rows(for: value, collapsed: []).count, 8)
    }

    func testTreeRowsPresentDataWithoutJSONPunctuation() throws {
        let source = #"{"title":"Briff Jason","features":["tree","validation"],"count":2,"active":true,"empty":null,"none":{},"list":[]}"#
        let rows = JSONTreeOutline.rows(for: try JSONParser.parse(source))
        let allVisibleText = rows.map { row in
            [row.label, row.detailText, row.countText ?? "", row.accessibleLabel].joined(separator: " ")
        }.joined(separator: " ")

        for punctuation in ["{", "}", "[", "]", "\""] {
            XCTAssertFalse(allVisibleText.contains(punctuation),
                           "Found JSON syntax punctuation \(punctuation) in tree text")
        }
        XCTAssertTrue(rows.contains { $0.label == "title" && $0.scalarText == "Briff Jason" })
        XCTAssertTrue(rows.contains { $0.label == "none" && $0.countText == "Empty object" })
        XCTAssertTrue(rows.contains { $0.label == "list" && $0.countText == "Empty array" })
        XCTAssertTrue(rows.contains { $0.label == "count" && $0.detailText == "2" })
        XCTAssertTrue(rows.contains { $0.label == "active" && $0.detailText == "true" })
        XCTAssertTrue(rows.contains { $0.label == "empty" && $0.detailText == "null" })
    }

    func testDocumentAnalysisRefreshesWhenTheSourceChanges() {
        let documentURL = URL(fileURLWithPath: "/tmp/example.json")
        var document = JSONDocument(
            url: documentURL,
            relativePath: "example.json",
            modifiedAt: Date(),
            content: #"{"a":1}"#
        )
        XCTAssertTrue(document.isValid)
        XCTAssertEqual(document.parsedValue, .object([JSONMember(key: "a", value: .number("1"))]))
        XCTAssertFalse(document.isDirty)

        document.replaceContent(with: #"{"a":}"#)
        XCTAssertFalse(document.isValid)
        XCTAssertNil(document.parsedValue)
        XCTAssertEqual(document.validationError?.column, 6)
        XCTAssertEqual(document.outline.rootKind, .invalid)
        XCTAssertTrue(document.isDirty)

        document.replaceContent(with: #"{"a":[1,2]}"#)
        XCTAssertTrue(document.isValid)
        XCTAssertNil(document.validationError)
        XCTAssertEqual(document.outline.rootKind, .object)
        XCTAssertEqual(document.outline.childCount, 1)
    }

    func testBundledSamplesAreAllValidJSONAndWelcomeIsFirst() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("BriffJason/Resources/Samples", isDirectory: true)
        let result = try DocumentStore.scanFolder(at: root)

        XCTAssertEqual(result.documents.count, 7)
        XCTAssertEqual(result.documents.first?.relativePath, "01-welcome.json")
        XCTAssertTrue(result.documents.contains { $0.relativePath == "02-syntax-lab.json" })
        XCTAssertTrue(result.documents.contains { $0.relativePath == "04-numbers.json" })
        XCTAssertTrue(result.documents.contains { $0.relativePath == "06-unicode-and-escapes.json" })
        XCTAssertTrue(result.documents.contains { $0.relativePath == "07-compact-request.json" })
        XCTAssertTrue(result.documents.allSatisfy { $0.relativePath.hasSuffix(".json") })
        XCTAssertTrue(result.documents.allSatisfy { !$0.relativePath.contains("/") })
        XCTAssertTrue(result.documents.allSatisfy(\.isLoading))
        XCTAssertTrue(result.failures.isEmpty)

        let loaded = try result.documents.map {
            try DocumentStore.loadDocument(at: $0.url, relativeTo: root)
        }
        XCTAssertTrue(loaded.allSatisfy(\.isValid))
        XCTAssertTrue(loaded.allSatisfy { $0.outline.lines.isEmpty == false })
        XCTAssertEqual(loaded.first?.outline.rootKind, .object)
        XCTAssertEqual(loaded.first?.outline.childCount, 6)

        let compact = try XCTUnwrap(
            loaded.first { $0.relativePath == "07-compact-request.json" }
        )
        XCTAssertEqual(compact.content.split(whereSeparator: \.isNewline).count, 1)
        XCTAssertEqual(compact.outline.rootKind, .object)
        XCTAssertEqual(compact.outline.childCount, 7)

        var allKinds = Set<JSONKind>()
        func visit(_ value: JSONValue) {
            allKinds.insert(value.kind)
            for child in value.children { visit(child.value) }
        }
        for document in loaded {
            visit(try XCTUnwrap(document.parsedValue))
        }
        XCTAssertEqual(allKinds, Set(JSONKind.allCasesForTests))
    }
}

private extension JSONKind {
    static let allCasesForTests: [JSONKind] = [
        .object, .array, .string, .number, .boolean, .null,
    ]
}
