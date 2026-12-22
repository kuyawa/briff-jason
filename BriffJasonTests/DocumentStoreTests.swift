import UniformTypeIdentifiers
import XCTest
@testable import BriffJason

final class DocumentStoreTests: XCTestCase {
    private func makeTemporaryFolder() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("JSONDocumentStoreTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: url)
        }
        return url
    }

    private func write(_ text: String, to url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    private func library() throws -> (root: URL, alpha: URL, beta: URL) {
        let root = try makeTemporaryFolder()
        let alpha = root.appendingPathComponent("alpha.json")
        let beta = root.appendingPathComponent("nested/beta.json")
        try write(#"{"name":"Alpha","items":[1,2,3]}"#, to: alpha)
        try write(#"{"name":"Zeta","active":true}"#, to: root.appendingPathComponent("zeta.json"))
        try write("# Notes\n\nNot a JSON document.", to: root.appendingPathComponent("notes.txt"))
        try write(#"{"name":"Nested"}"#, to: beta)
        try write(#"{"hidden":true}"#, to: root.appendingPathComponent(".hidden.json"))
        try write(#"{"dependency":true}"#, to: root.appendingPathComponent("node_modules/pkg/README.json"))
        try write("not json", to: root.appendingPathComponent("image.png"))
        try write(#"{"name":"Markdown"}"#, to: root.appendingPathComponent("readme.md"))
        return (root, alpha, beta)
    }

    func testScanFolderListsOnlyTopLevelJSONFilesAsPlaceholders() throws {
        let (root, _, _) = try library()

        let result = try DocumentStore.scanFolder(at: root)

        XCTAssertEqual(result.documents.map(\.relativePath), ["alpha.json", "zeta.json"])
        XCTAssertTrue(result.failures.isEmpty)
        XCTAssertTrue(result.documents.allSatisfy(\.isLoading))
        XCTAssertTrue(result.documents.allSatisfy { $0.content.isEmpty && $0.outline.lines.isEmpty })
        XCTAssertEqual(result.documents.first?.outline.title, "Alpha")
        XCTAssertEqual(result.documents.map(\.fileName), ["alpha.json", "zeta.json"])
    }

    func testLoadSingleFileUsesFileNameAsFallbackTitleAndHasNoRelativeParents() throws {
        let (root, alpha, _) = try library()
        let document = try DocumentStore.loadDocument(at: alpha, relativeTo: nil)

        XCTAssertEqual(document.relativePath, "alpha.json")
        XCTAssertEqual(document.title, "Alpha")
        XCTAssertFalse(document.url.path.hasPrefix(root.path + "/nested"))
        XCTAssertFalse(document.isDirty)
        XCTAssertTrue(document.isValid)
        XCTAssertEqual(document.outline.rootKind, .object)
        XCTAssertEqual(document.outline.childCount, 2)
        XCTAssertEqual(document.parsedValue, .object([
            JSONMember(key: "name", value: .string("Alpha")),
            JSONMember(key: "items", value: .array([.number("1"), .number("2"), .number("3")])),
        ]))
    }

    func testOnlyJSONIsSupportedRegisteredAndAvailableToPanels() {
        XCTAssertEqual(JSONFileSupport.extensions, ["json"])
        XCTAssertTrue(JSONFileSupport.isSupported(URL(fileURLWithPath: "/tmp/data.json")))
        XCTAssertTrue(JSONFileSupport.isSupported(URL(fileURLWithPath: "/tmp/DATA.JSON")))
        XCTAssertFalse(JSONFileSupport.isSupported(URL(fileURLWithPath: "/tmp/data.md")))
        XCTAssertFalse(JSONFileSupport.isSupported(URL(fileURLWithPath: "/tmp/data.txt")))
        XCTAssertTrue(JSONFileSupport.isListedInFolder(URL(fileURLWithPath: "/tmp/data.json")))
        XCTAssertFalse(JSONFileSupport.isListedInFolder(URL(fileURLWithPath: "/tmp/data.json.txt")))
        XCTAssertEqual(JSONFileSupport.openPanelContentTypes, [.json])
        XCTAssertEqual(JSONFileSupport.savePanelContentType, .json)
        XCTAssertEqual(JSONFileSupport.contentTypes.map(\.identifier), ["public.json"])
    }

    func testInfoPlistDeclaresOnlySystemPublicJSONAsADocumentType() throws {
        let infoURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("BriffJason/Info.plist")
        let data = try Data(contentsOf: infoURL)
        let plist = try XCTUnwrap(
            try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
                as? [String: Any]
        )

        XCTAssertEqual(plist["CFBundleDisplayName"] as? String, "Briff Jason")
        XCTAssertEqual(plist["CFBundleName"] as? String, "Briff Jason")
        XCTAssertNil(plist["UTImportedTypeDeclarations"])
        let documentTypes = try XCTUnwrap(plist["CFBundleDocumentTypes"] as? [[String: Any]])
        XCTAssertEqual(documentTypes.count, 1)
        XCTAssertEqual(documentTypes[0]["CFBundleTypeName"] as? String, "JSON Document")
        XCTAssertEqual(documentTypes[0]["LSItemContentTypes"] as? [String], ["public.json"])
        XCTAssertFalse(documentTypes[0].keys.contains("CFBundleTypeExtensions"))
    }

    func testEntitlementsRemoveTheObsoleteNetworkClientAndKeepPrinting() throws {
        let entitlementsURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("BriffJason/BriffJason.entitlements")
        let data = try Data(contentsOf: entitlementsURL)
        let plist = try XCTUnwrap(
            try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
                as? [String: Any]
        )
        XCTAssertEqual(plist["com.apple.security.app-sandbox"] as? Bool, true)
        XCTAssertEqual(plist["com.apple.security.files.bookmarks.app-scope"] as? Bool, true)
        XCTAssertEqual(plist["com.apple.security.files.user-selected.read-write"] as? Bool, true)
        XCTAssertEqual(plist["com.apple.security.print"] as? Bool, true)
        XCTAssertNil(plist["com.apple.security.network.client"])
    }

    func testUnsupportedAndMissingFilesReturnReadableErrors() throws {
        let root = try makeTemporaryFolder()
        let image = root.appendingPathComponent("picture.png")
        try Data([1, 2, 3]).write(to: image)

        XCTAssertThrowsError(try DocumentStore.loadDocument(at: image)) { error in
            guard case DocumentStoreError.unsupportedFile(let name) = error else {
                return XCTFail("Expected unsupportedFile, got \(error)")
            }
            XCTAssertEqual(name, "picture.png")
            XCTAssertEqual(error.localizedDescription, "“picture.png” isn’t a JSON file.")
        }

        XCTAssertThrowsError(
            try DocumentStore.loadDocument(at: root.appendingPathComponent("missing.json"))
        ) { error in
            guard case DocumentStoreError.notFound(let name) = error else {
                return XCTFail("Expected notFound, got \(error)")
            }
            XCTAssertEqual(name, "missing.json")
        }
    }

    func testBOMIsRemovedAndLegacyEncodingStillDecodes() throws {
        var bom = Data([0xEF, 0xBB, 0xBF])
        bom.append(Data(#"{"hello":"world"}"#.utf8))
        XCTAssertEqual(DocumentStore.decode(data: bom), #"{"hello":"world"}"#)

        let latin1 = try XCTUnwrap(#"{"name":"Café"}"#.data(using: .isoLatin1))
        XCTAssertEqual(DocumentStore.decode(data: latin1), #"{"name":"Café"}"#)
        XCTAssertEqual(DocumentStore.decode(data: Data()), "")
    }

    func testFilesLargerThanTheLimitAreRejectedWithoutReadingThem() throws {
        let root = try makeTemporaryFolder()
        let file = root.appendingPathComponent("huge.json")
        FileManager.default.createFile(atPath: file.path, contents: nil)
        let handle = try FileHandle(forWritingTo: file)
        try handle.truncate(atOffset: UInt64(JSONFileSupport.maximumFileSize + 1))
        try handle.close()

        XCTAssertThrowsError(try DocumentStore.loadDocument(at: file)) { error in
            guard case DocumentStoreError.fileTooLarge = error else {
                return XCTFail("Expected fileTooLarge, got \(error)")
            }
        }
    }

    func testSavingWritesUTF8Text() throws {
        let root = try makeTemporaryFolder()
        let file = root.appendingPathComponent("note.json")
        let source = #"{"greeting":"Héllo → world"}"# + "\n"
        try DocumentStore.save(source, to: file)
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), source)
    }
}
