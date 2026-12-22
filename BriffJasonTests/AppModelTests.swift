import AppKit
import XCTest
@testable import BriffJason

@MainActor
final class AppModelTests: XCTestCase {
    private func makeDefaults() -> (defaults: UserDefaults, suite: String) {
        let suite = "BriffJasonTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return (defaults, suite)
    }

    private func makeModel(
        defaults: UserDefaults? = nil,
        launchArguments: [String] = []
    ) -> AppModel {
        let resolvedDefaults: UserDefaults
        if let defaults {
            resolvedDefaults = defaults
        } else {
            resolvedDefaults = makeDefaults().defaults
        }
        return AppModel(defaults: resolvedDefaults, launchArguments: launchArguments)
    }

    private func write(_ text: String, to url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    private func makeLibrary() throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("BriffJasonAppModelTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: root)
        }
        try write(#"{"name":"Alpha","items":[1,2,3]}"#, to: root.appendingPathComponent("alpha.json"))
        try write(#"{"name":"Zeta","active":true}"#, to: root.appendingPathComponent("zeta.json"))
        try write("Not a JSON document.", to: root.appendingPathComponent("notes.txt"))
        try write(#"{"name":"Beta"}"#, to: root.appendingPathComponent("nested/beta.json"))
        try write(#"{"hidden":true}"#, to: root.appendingPathComponent(".hidden.json"))
        try write(#"{"dependency":true}"#, to: root.appendingPathComponent("node_modules/pkg/README.json"))
        try write("# Markdown", to: root.appendingPathComponent("readme.md"))
        return root
    }

    private func waitForScan(_ model: AppModel, timeout: TimeInterval = 5) async {
        let deadline = Date().addingTimeInterval(timeout)
        while (model.isLoadingFolder || model.hasPendingDocumentLoads) && Date() < deadline {
            try? await Task.sleep(for: .milliseconds(25))
        }
        XCTAssertFalse(model.isLoadingFolder, "Folder scan did not finish within \(timeout)s")
        XCTAssertFalse(model.hasPendingDocumentLoads,
                       "Folder documents did not finish loading within \(timeout)s")
    }

    func testOpenFolderShowsCardsAndShowsTheFirstSortedFile() async throws {
        let root = try makeLibrary()
        let model = makeModel()

        model.openFolder(root)
        await waitForScan(model)

        XCTAssertEqual(model.documents.map(\.relativePath), ["alpha.json", "zeta.json"])
        XCTAssertTrue(model.documents.allSatisfy(\.isLoaded))
        XCTAssertTrue(model.documents.allSatisfy(\.isValid))
        XCTAssertEqual(model.selectedDocument?.relativePath, "alpha.json")
        XCTAssertEqual(model.mode, .view)
        XCTAssertTrue(model.isLibraryMode)
        XCTAssertTrue(model.showsFileSidebar)
        XCTAssertNil(model.alert)
        XCTAssertEqual(model.saveState, .saved)
        XCTAssertEqual(model.selectedDocument?.outline.rootKind, .object)
    }

    func testPlaceholderCannotBeEditedOrFormattedUntilItsContentLoads() {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("BriffJasonPlaceholder-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("unloaded.json")
        let placeholder = JSONDocument(
            placeholderAt: url,
            relativePath: "unloaded.json",
            modifiedAt: Date()
        )
        let model = makeModel()
        model.documents = [placeholder]
        model.selectedDocumentID = placeholder.id

        XCTAssertTrue(model.hasPendingDocumentLoads)
        XCTAssertFalse(model.isSelectedDocumentReady)
        XCTAssertFalse(model.canFormatSelectedDocument)

        model.setMode(.edit)
        XCTAssertEqual(model.mode, .view)
        XCTAssertFalse(model.formatSelectedDocument())

        model.updateSource(for: placeholder.id, text: #"{"replacement":true}"#)
        XCTAssertEqual(model.selectedDocument?.content, "")
        XCTAssertFalse(model.selectedDocument?.isDirty ?? true)
    }

    func testOpeningASingleFileHidesTheLibrarySidebar() throws {
        let root = try makeLibrary()
        let defaults = makeDefaults()
        defer { defaults.defaults.removePersistentDomain(forName: defaults.suite) }
        let model = makeModel(defaults: defaults.defaults)

        let didOpen = model.openFile(root.appendingPathComponent("alpha.json"))

        XCTAssertTrue(didOpen)
        XCTAssertEqual(model.documents.count, 1)
        XCTAssertEqual(model.selectedDocument?.relativePath, "alpha.json")
        XCTAssertTrue(model.folderURL == nil)
        XCTAssertFalse(model.isLibraryMode)
        XCTAssertFalse(model.showsFileSidebar)
        XCTAssertEqual(model.mode, .view)
        XCTAssertTrue(model.selectedDocument?.isValid == true)

        model.setMode(.edit)
        XCTAssertEqual(model.mode, .edit)

        model.closeDocument()
        XCTAssertTrue(model.documents.isEmpty)
        XCTAssertNil(model.selectedDocumentID)
        XCTAssertNil(model.folderURL)
        XCTAssertEqual(model.mode, .view)
        XCTAssertEqual(model.saveState, .idle)
    }

    func testClickingACardAlwaysReturnsToViewAndRequestsAFreshAllOpenTree() async throws {
        let root = try makeLibrary()
        let model = makeModel()
        model.openFolder(root)
        await waitForScan(model)

        model.searchText = "zeta"
        XCTAssertEqual(model.filteredDocuments.map(\.relativePath), ["zeta.json"])

        let zeta = try XCTUnwrap(model.filteredDocuments.first)
        model.setMode(.edit)
        let tokenBefore = model.treeResetToken
        model.selectDocument(zeta.id)

        XCTAssertEqual(model.selectedDocumentID, zeta.id)
        XCTAssertEqual(model.mode, .view)
        XCTAssertEqual(model.selectedDocument?.title, "Zeta")
        XCTAssertEqual(model.searchText, "zeta")
        XCTAssertNotEqual(model.treeResetToken, tokenBefore)

        let tokenAfter = model.treeResetToken
        model.selectDocument(zeta.id)
        XCTAssertNotEqual(model.treeResetToken, tokenAfter,
                          "Selecting the same card again should still ask the tree to start all-open")
    }

    func testTypedEditStaysInMemoryUntilExplicitSave() async throws {
        let root = try makeLibrary()
        let model = makeModel()
        model.openFolder(root)
        await waitForScan(model)
        let id = try XCTUnwrap(model.selectedDocumentID)
        let alphaURL = root.appendingPathComponent("alpha.json")
        let changed = #"{"name":"Alpha","items":[1,2,3],"edited":true}"#

        model.setMode(.edit)
        model.updateSource(for: id, text: changed)

        XCTAssertTrue(model.selectedDocument?.isDirty == true)
        XCTAssertEqual(model.saveState, .editing)
        XCTAssertNil(model.selectedDocument?.validationError)

        try await Task.sleep(for: .milliseconds(900))
        XCTAssertEqual(try String(contentsOf: alphaURL, encoding: .utf8),
                       #"{"name":"Alpha","items":[1,2,3]}"#)
        XCTAssertTrue(model.selectedDocument?.isDirty == true)
        XCTAssertEqual(model.saveState, .editing)

        XCTAssertTrue(model.saveSelectedNow())
        XCTAssertEqual(try String(contentsOf: alphaURL, encoding: .utf8), changed)
        XCTAssertEqual(model.selectedDocument?.content, changed)
        XCTAssertFalse(model.selectedDocument?.isDirty ?? true)
        XCTAssertEqual(model.saveState, .saved)
    }

    func testSelectingAnotherFileKeepsPendingEditsAndDirtyState() async throws {
        let root = try makeLibrary()
        let model = makeModel()
        model.openFolder(root)
        await waitForScan(model)
        let alphaID = try XCTUnwrap(model.selectedDocumentID)
        let zeta = try XCTUnwrap(model.documents.first { $0.relativePath == "zeta.json" })
        let changed = #"{"name":"Alpha","saved":"before moving on"}"#

        model.setMode(.edit)
        model.updateSource(for: alphaID, text: changed)
        model.selectDocument(zeta.id)

        XCTAssertEqual(try String(contentsOf: root.appendingPathComponent("alpha.json"),
                                  encoding: .utf8), #"{"name":"Alpha","items":[1,2,3]}"#)
        XCTAssertEqual(model.selectedDocument?.relativePath, "zeta.json")
        XCTAssertEqual(model.mode, .view)
        XCTAssertEqual(model.saveState, .saved)
        let alpha = try XCTUnwrap(model.documents.first { $0.id == alphaID })
        XCTAssertTrue(alpha.isDirty)
        XCTAssertEqual(alpha.content, changed)
        XCTAssertTrue(model.hasUnsavedChanges)

        model.selectDocument(alphaID)
        XCTAssertEqual(model.selectedDocument?.content, changed)
        XCTAssertEqual(model.mode, .view)
        XCTAssertEqual(model.saveState, .editing)
        XCTAssertTrue(model.saveSelectedNow())
        XCTAssertEqual(try String(contentsOf: root.appendingPathComponent("alpha.json"),
                                  encoding: .utf8), changed)
    }

    func testSwitchingBackToViewKeepsPendingEditsWithoutSaving() async throws {
        let root = try makeLibrary()
        let model = makeModel()
        model.openFolder(root)
        await waitForScan(model)
        let id = try XCTUnwrap(model.selectedDocumentID)
        let changed = #"{"name":"Alpha","changed":true}"#

        model.setMode(.edit)
        model.updateSource(for: id, text: changed)
        model.setMode(.view)

        XCTAssertEqual(model.mode, .view)
        XCTAssertEqual(try String(contentsOf: root.appendingPathComponent("alpha.json"),
                                  encoding: .utf8), #"{"name":"Alpha","items":[1,2,3]}"#)
        XCTAssertEqual(model.selectedDocument?.content, changed)
        XCTAssertTrue(model.selectedDocument?.isDirty ?? false)
        XCTAssertEqual(model.saveState, .editing)
        XCTAssertEqual(model.selectedDocument?.validationError, nil)
    }

    func testInvalidIntermediateTextStaysUnsavedUntilExplicitSave() async throws {
        let root = try makeLibrary()
        let model = makeModel()
        model.openFile(root.appendingPathComponent("alpha.json"))
        let id = try XCTUnwrap(model.selectedDocumentID)
        let invalid = "{\n  \"name\": \"Alpha\",\n}"

        model.setMode(.edit)
        model.updateSource(for: id, text: invalid)

        XCTAssertEqual(model.mode, .edit)
        XCTAssertFalse(model.selectedDocument?.isValid ?? true)
        XCTAssertNil(model.selectedDocument?.parsedValue)
        XCTAssertEqual(model.selectedDocument?.validationError?.line, 3)
        XCTAssertEqual(model.selectedDocument?.validationError?.column, 1)
        XCTAssertEqual(model.selectedDocument?.validationError?.diagnostic,
                       "Line 3, column 1 — trailing comma before '}'")
        XCTAssertEqual(model.selectedDocument?.outline.structureSummary, "Invalid JSON")
        XCTAssertFalse(model.canFormatSelectedDocument)

        try await Task.sleep(for: .milliseconds(900))
        XCTAssertEqual(try String(contentsOf: root.appendingPathComponent("alpha.json"),
                                  encoding: .utf8), #"{"name":"Alpha","items":[1,2,3]}"#)
        XCTAssertTrue(model.selectedDocument?.isDirty == true)
        XCTAssertEqual(model.saveState, .editing)

        XCTAssertTrue(model.saveSelectedNow())
        XCTAssertEqual(try String(contentsOf: root.appendingPathComponent("alpha.json"),
                                  encoding: .utf8), invalid)
        XCTAssertFalse(model.selectedDocument?.isDirty ?? true)
        XCTAssertEqual(model.saveState, .saved)
        XCTAssertNotNil(model.selectedDocument?.validationError)

        model.setMode(.view)
        XCTAssertEqual(model.mode, .view)
        XCTAssertNil(model.selectedDocument?.parsedValue)
        XCTAssertEqual(model.selectedDocument?.validationError?.line, 3)
        XCTAssertFalse(model.canPrintSelectedDocument)

        model.setMode(.edit)
        let repaired = #"{"name":"Alpha","repaired":true}"#
        model.updateSource(for: id, text: repaired)

        XCTAssertTrue(model.selectedDocument?.isValid ?? false)
        XCTAssertNil(model.selectedDocument?.validationError)
        XCTAssertNotNil(model.selectedDocument?.parsedValue)
        XCTAssertTrue(model.canFormatSelectedDocument)
        XCTAssertTrue(model.canPrintSelectedDocument)

        model.setMode(.view)
        XCTAssertEqual(model.selectedDocument?.content, repaired)
        XCTAssertNotNil(model.selectedDocument?.parsedValue)
    }

    func testRefreshPreservesSelectionAndEditModeAndFindsNewFiles() async throws {
        let root = try makeLibrary()
        let model = makeModel()
        model.openFolder(root)
        await waitForScan(model)
        model.setMode(.edit)
        model.toggleFileSidebar()
        XCTAssertFalse(model.showsFileSidebar)

        try write(#"{"name":"A newly added file"}"#, to: root.appendingPathComponent("aa-new.json"))
        model.refreshFolder()
        await waitForScan(model)

        XCTAssertEqual(model.documents.count, 3)
        XCTAssertEqual(model.documents.first?.relativePath, "aa-new.json")
        XCTAssertEqual(model.selectedDocument?.relativePath, "alpha.json")
        XCTAssertEqual(model.mode, .edit)
        XCTAssertFalse(model.showsFileSidebar)
    }

    func testDroppingSeveralFilesFromOneFolderOpensTheirFolderAndSelectsTheDroppedFile() async throws {
        let root = try makeLibrary()
        let model = makeModel()
        let zeta = root.appendingPathComponent("zeta.json")
        let notes = root.appendingPathComponent("notes.txt")

        model.openDropped([zeta, notes])
        await waitForScan(model)

        XCTAssertEqual(model.documents.count, 2)
        XCTAssertEqual(model.selectedDocument?.relativePath, "zeta.json")
        XCTAssertEqual(model.folderURL?.standardizedFileURL, root.standardizedFileURL)
    }

    func testDroppingFilesFromDifferentFoldersMakesAMultiFileLibrary() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("BriffJasonDroppedFiles-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        let one = root.appendingPathComponent("one/one.json")
        let two = root.appendingPathComponent("two/two.json")
        try write(#"{"name":"One"}"#, to: one)
        try write(#"{"name":"Two"}"#, to: two)
        let model = makeModel()

        model.openDropped([two, one])

        XCTAssertEqual(model.documents.map(\.relativePath), ["one.json", "two.json"])
        XCTAssertEqual(model.selectedDocument?.relativePath, "one.json")
        XCTAssertNil(model.folderURL)
        XCTAssertTrue(model.isLibraryMode)
        XCTAssertTrue(model.showsFileSidebar)
        XCTAssertEqual(model.mode, .view)
    }

    func testDroppingNonJSONShowsAnAlert() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("BriffJasonDropRejected-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        let first = root.appendingPathComponent("note.md")
        let second = root.appendingPathComponent("other.txt")
        try write("# Not JSON", to: first)
        try write("Still not JSON", to: second)
        let model = makeModel()

        model.openDropped([first, second])

        XCTAssertTrue(model.documents.isEmpty)
        XCTAssertEqual(model.alert?.title, "Nothing to open")
        XCTAssertEqual(model.alert?.message, "Drop a JSON file or a folder of JSON files.")
    }

    func testEmptyFolderIsAValidLibraryWithNoSelection() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("BriffJasonEmptyFolder-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        let model = makeModel()

        model.openFolder(root)
        await waitForScan(model)

        XCTAssertTrue(model.documents.isEmpty)
        XCTAssertNil(model.selectedDocumentID)
        XCTAssertEqual(model.folderURL?.standardizedFileURL, root.standardizedFileURL)
        XCTAssertTrue(model.showsFileSidebar)
        XCTAssertEqual(model.mode, .view)
        XCTAssertEqual(model.saveState, .idle)
    }

    func testSearchMatchesTitlePathAndJSONSummaryMetadata() async throws {
        let root = try makeLibrary()
        let model = makeModel()
        model.openFolder(root)
        await waitForScan(model)

        model.searchText = "zeta"
        XCTAssertEqual(model.filteredDocuments.map(\.fileName), ["zeta.json"])

        model.searchText = "items"
        XCTAssertEqual(model.filteredDocuments.map(\.fileName), ["alpha.json"])

        model.searchText = "did not match"
        XCTAssertTrue(model.filteredDocuments.isEmpty)

        model.searchText = "  "
        XCTAssertEqual(model.filteredDocuments.count, 2)
    }

    func testFontAndThemePreferencesClampAndPersist() {
        let pair = makeDefaults()
        defer { pair.defaults.removePersistentDomain(forName: pair.suite) }
        let model = makeModel(defaults: pair.defaults)

        XCTAssertEqual(model.theme, .system)
        XCTAssertEqual(model.fontSize, 16)
        XCTAssertTrue(model.canIncreaseFontSize)

        model.cycleTheme()
        XCTAssertEqual(model.theme, .light)
        model.cycleTheme()
        XCTAssertEqual(model.theme, .dark)
        model.cycleTheme()
        XCTAssertEqual(model.theme, .system)
        model.setTheme(.dark)

        model.increaseFontSize()
        XCTAssertEqual(model.fontSize, 17)
        model.setFontSize(100)
        XCTAssertEqual(AppModel.maximumFontSize, 24)
        XCTAssertEqual(model.fontSize, AppModel.maximumFontSize)
        XCTAssertFalse(model.canIncreaseFontSize)
        model.setFontSize(-100)
        XCTAssertEqual(model.fontSize, AppModel.minimumFontSize)
        XCTAssertFalse(model.canDecreaseFontSize)
        model.resetFontSize()
        XCTAssertEqual(model.fontSize, AppModel.defaultFontSize)

        let reloaded = makeModel(defaults: pair.defaults)
        XCTAssertEqual(reloaded.theme, .dark)
        XCTAssertEqual(reloaded.fontSize, AppModel.defaultFontSize)
    }

    func testStoredFontSizeAbove24IsClampedWhenLoaded() {
        let pair = makeDefaults()
        defer { pair.defaults.removePersistentDomain(forName: pair.suite) }
        pair.defaults.set(30, forKey: "BriffJason.fontSize")

        let model = makeModel(defaults: pair.defaults)

        XCTAssertEqual(model.fontSize, 24)
        XCTAssertFalse(model.canIncreaseFontSize)
        model.decreaseFontSize()
        XCTAssertEqual(model.fontSize, 23)
        XCTAssertTrue(model.canIncreaseFontSize)
    }

    func testLastWindowCloseTerminatesTheApp() {
        let delegate = AppDelegate()
        XCTAssertTrue(delegate.applicationShouldTerminateAfterLastWindowClosed(NSApplication.shared))
    }

    func testDefaultJSONMenuActionAsksForConfirmation() {
        let pair = makeDefaults()
        defer { pair.defaults.removePersistentDomain(forName: pair.suite) }
        let model = makeModel(defaults: pair.defaults)

        XCTAssertNil(model.alert)
        model.promptToSetDefaultJSONApp()

        XCTAssertEqual(model.alert?.kind, .confirmDefaultJSONApp)
        XCTAssertEqual(model.alert?.title, "Set Briff Jason as the default app?")
        XCTAssertTrue(model.alert?.message.contains(".json") == true)
        XCTAssertTrue(model.alert?.message.contains("JSON files") == true)
        XCTAssertTrue(model.alert?.message.contains("You can change this later in Finder") == true)
    }

    func testBootstrapOpensAPathSuppliedForTerminalLaunch() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("BriffJasonLaunch-\(UUID().uuidString)", isDirectory: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("launched-note.json")
        try write(#"{"launched":true,"path":"command line"}"#, to: file)
        let model = makeModel(launchArguments: ["BriffJason", "--open-path", file.path])

        model.bootstrap()

        XCTAssertEqual(model.documents.count, 1)
        XCTAssertEqual(model.selectedDocument?.title, "Launched note")
        XCTAssertTrue(model.selectedDocument?.isValid == true)
        XCTAssertEqual(model.mode, .view)
    }

    func testReopeningRestoresTheLastFolderAndSelectedFile() async throws {
        let root = try makeLibrary()
        let pair = makeDefaults()
        defer { pair.defaults.removePersistentDomain(forName: pair.suite) }
        let firstRun = makeModel(defaults: pair.defaults)
        firstRun.openFolder(root)
        await waitForScan(firstRun)
        let zeta = try XCTUnwrap(firstRun.documents.first { $0.relativePath == "zeta.json" })
        firstRun.selectDocument(zeta.id)
        XCTAssertNotNil(pair.defaults.data(forKey: "BriffJason.lastFolderBookmark"))
        pair.defaults.removeObject(forKey: "BriffJason.lastFolderPath")

        let secondRun = makeModel(defaults: pair.defaults)
        secondRun.bootstrap()
        await waitForScan(secondRun)

        XCTAssertEqual(secondRun.folderURL?.standardizedFileURL.path,
                       root.standardizedFileURL.path)
        XCTAssertEqual(secondRun.documents.count, 2)
        XCTAssertEqual(secondRun.selectedDocument?.relativePath, "zeta.json")
        XCTAssertEqual(secondRun.mode, .view)
    }

    func testReopeningRestoresTheLastSingleFileWithoutTheFolderList() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("BriffJasonLastFile-\(UUID().uuidString)", isDirectory: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("second.json")
        try write(#"{"name":"Second","restored":true}"#, to: file)
        let pair = makeDefaults()
        defer { pair.defaults.removePersistentDomain(forName: pair.suite) }

        let firstRun = makeModel(defaults: pair.defaults)
        XCTAssertTrue(firstRun.openFile(file))
        XCTAssertEqual(firstRun.documents.count, 1)
        XCTAssertNotNil(pair.defaults.data(forKey: "BriffJason.lastSingleFileBookmark"))
        pair.defaults.removeObject(forKey: "BriffJason.lastSingleFilePath")
        pair.defaults.removeObject(forKey: "BriffJason.lastFolderPath")

        let secondRun = makeModel(defaults: pair.defaults)
        secondRun.bootstrap()

        XCTAssertEqual(secondRun.documents.map(\.url).map(\.standardizedFileURL.path),
                       [file.standardizedFileURL.path])
        XCTAssertNil(secondRun.folderURL)
        XCTAssertFalse(secondRun.isLibraryMode)
        XCTAssertTrue(secondRun.selectedDocument?.isValid == true)
    }

    func testCreatingANewFileInsideTheOpenFolderAddsItAndOpensEditMode() async throws {
        let root = try makeLibrary()
        let pair = makeDefaults()
        defer { pair.defaults.removePersistentDomain(forName: pair.suite) }
        let model = makeModel(defaults: pair.defaults)
        model.openFolder(root)
        await waitForScan(model)

        let requested = root.appendingPathComponent("new-note")
        let created = requested.appendingPathExtension("json")
        XCTAssertTrue(model.createNewDocument(at: requested))
        await waitForScan(model)

        XCTAssertEqual(model.folderURL?.standardizedFileURL.path, root.standardizedFileURL.path)
        XCTAssertEqual(model.documents.count, 3)
        XCTAssertEqual(model.selectedDocument?.url.standardizedFileURL.path,
                       created.standardizedFileURL.path)
        XCTAssertEqual(model.mode, .edit)
        XCTAssertEqual(try String(contentsOf: created, encoding: .utf8), "{}")
        XCTAssertEqual(model.selectedDocument?.content, "{}")
        XCTAssertTrue(model.selectedDocument?.isValid == true)
    }

    func testCreatingANewFileOutsideTheOpenFolderOpensAsASingleFileInEditMode() throws {
        let root = try makeLibrary()
        let destination = FileManager.default.temporaryDirectory
            .appendingPathComponent("BriffJasonNewFile-\(UUID().uuidString)", isDirectory: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: destination) }
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        let model = makeModel()
        XCTAssertTrue(model.openFile(root.appendingPathComponent("alpha.json")))
        let newFile = destination.appendingPathComponent("new-note.json")

        XCTAssertTrue(model.createNewDocument(at: newFile))

        XCTAssertEqual(model.documents.count, 1)
        XCTAssertEqual(model.selectedDocument?.url.standardizedFileURL.path,
                       newFile.standardizedFileURL.path)
        XCTAssertNil(model.folderURL)
        XCTAssertEqual(model.mode, .edit)
        XCTAssertTrue(FileManager.default.fileExists(atPath: newFile.path))
        XCTAssertEqual(try String(contentsOf: newFile, encoding: .utf8), "{}")
    }

    func testCreatingANewFileWithANonJSONExtensionIsRejected() throws {
        let destination = FileManager.default.temporaryDirectory
            .appendingPathComponent("BriffJasonBadNewFile-\(UUID().uuidString)", isDirectory: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: destination) }
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        let model = makeModel()
        let bad = destination.appendingPathComponent("wrong.md")

        XCTAssertFalse(model.createNewDocument(at: bad))
        XCTAssertTrue(model.documents.isEmpty)
        XCTAssertEqual(model.alert?.title, "Couldn’t create “wrong.md”")
        XCTAssertEqual(model.alert?.message, "Use a JSON file name ending in .json.")
    }

    func testUnsupportedFileShowsAnAlertInsteadOfChangingTheWorkspace() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("BriffJasonUnsupported-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("picture.png")
        try Data([1, 2, 3]).write(to: file)
        let model = makeModel()

        let opened = model.openFile(file)

        XCTAssertFalse(opened)
        XCTAssertTrue(model.documents.isEmpty)
        XCTAssertEqual(model.alert?.title, "Couldn’t open “picture.png”")
        XCTAssertEqual(model.alert?.message, "“picture.png” isn’t a JSON file.")
    }

    func testIndentIsDisabledInViewAndCyclesFourTwoCompactInEdit() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("BriffJasonFormat-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("data.json")
        let source = #"{"z":1,"a":[true,null,"x"],"precise":1.2300}"#
        try write(source, to: file)
        let originalValue = try JSONParser.parse(source)
        let model = makeModel()

        XCTAssertTrue(model.openFile(file))
        XCTAssertEqual(model.mode, .view)
        XCTAssertFalse(model.canFormatSelectedDocument)
        XCTAssertFalse(model.formatSelectedDocument())
        XCTAssertEqual(model.selectedDocument?.content, source)
        XCTAssertEqual(model.selectedDocument?.indentation, .compact)

        model.setMode(.edit)
        XCTAssertTrue(model.canFormatSelectedDocument)
        XCTAssertEqual(model.selectedDocument?.indentation, .compact)
        XCTAssertEqual(model.formatActionTitle, "Format with 4 spaces")
        XCTAssertEqual(model.formatSymbolName, "chevron.right")
        XCTAssertEqual(model.formatControlTitle, "Indent")
        XCTAssertEqual(model.formatAccessibilityValue, "Next: 4 spaces; then: 2 spaces")
        XCTAssertTrue(model.formatHelpText.contains("then: 2 spaces"))

        XCTAssertTrue(model.formatSelectedDocument())
        XCTAssertEqual(model.mode, .edit)
        XCTAssertEqual(model.selectedDocument?.indentation, .four)
        XCTAssertEqual(model.formatActionTitle, "Format with 2 spaces")
        XCTAssertEqual(model.formatSymbolName, "chevron.left")
        XCTAssertEqual(model.formatControlTitle, "Indent")
        XCTAssertEqual(model.selectedDocument?.parsedValue, originalValue)
        let fourSource = try XCTUnwrap(model.selectedDocument?.content)
        XCTAssertTrue(fourSource.contains("\n    \"z\": 1"))
        XCTAssertTrue(fourSource.contains(#""precise": 1.2300"#))
        XCTAssertEqual(model.saveState, .editing)
        XCTAssertTrue(model.selectedDocument?.isDirty == true)

        XCTAssertTrue(model.formatSelectedDocument())
        XCTAssertEqual(model.selectedDocument?.indentation, .two)
        XCTAssertEqual(model.formatActionTitle, "Minify to one line")
        XCTAssertEqual(model.formatSymbolName, "minus")
        XCTAssertEqual(model.formatControlTitle, "Compact")
        let twoSource = try XCTUnwrap(model.selectedDocument?.content)
        XCTAssertTrue(twoSource.contains("\n  \"z\": 1"))
        XCTAssertFalse(twoSource.contains("\n    \"z\": 1"))
        XCTAssertEqual(model.selectedDocument?.parsedValue, originalValue)
        XCTAssertEqual(try JSONParser.parse(twoSource), originalValue)

        XCTAssertTrue(model.formatSelectedDocument())
        XCTAssertEqual(model.selectedDocument?.indentation, .compact)
        XCTAssertEqual(model.formatActionTitle, "Format with 4 spaces")
        XCTAssertEqual(model.formatSymbolName, "chevron.right")
        XCTAssertEqual(model.formatControlTitle, "Indent")
        let compactSource = try XCTUnwrap(model.selectedDocument?.content)
        XCTAssertFalse(compactSource.contains("\n"))
        XCTAssertEqual(compactSource, source)
        XCTAssertEqual(try JSONParser.parse(compactSource), originalValue)

        XCTAssertTrue(model.formatSelectedDocument())
        XCTAssertEqual(model.selectedDocument?.indentation, .four)
        XCTAssertEqual(model.selectedDocument?.content, fourSource)

        // Formatting is in-memory just like typing: waiting must leave the
        // original file untouched.
        try await Task.sleep(for: .milliseconds(900))
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), source)
        XCTAssertEqual(model.saveState, .editing)
        XCTAssertTrue(model.selectedDocument?.isDirty == true)

        // Switching to View must not flush a formatting-only edit either.
        model.setMode(.view)
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), source)
        XCTAssertEqual(model.saveState, .editing)

        // Explicit Save is what commits the formatted document.
        model.setMode(.edit)
        XCTAssertTrue(model.saveSelectedNow())
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), fourSource)
        XCTAssertEqual(model.saveState, .saved)
        XCTAssertFalse(model.selectedDocument?.isDirty ?? true)
    }

    func testIndentPreviewIsDiscardedOnCloseWithoutSaving() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("BriffJasonDiscardFormat-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("compact.json")
        let source = #"{"a":1,"b":[2,3]}"#
        try write(source, to: file)
        let model = makeModel()
        XCTAssertTrue(model.openFile(file))
        model.setMode(.edit)
        XCTAssertTrue(model.formatSelectedDocument())
        let formatted = try XCTUnwrap(model.selectedDocument?.content)
        XCTAssertNotEqual(formatted, source)
        XCTAssertTrue(model.selectedDocument?.isDirty ?? false)

        // Neither time nor closing without choosing Save may overwrite the file.
        try await Task.sleep(for: .milliseconds(900))
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), source)
        XCTAssertEqual(model.saveState, .editing)

        var prompts: [[String]] = []
        model.unsavedChangesResponder = { names in
            prompts.append(names)
            return .discard
        }
        model.closeDocument()
        XCTAssertEqual(prompts, [["compact.json"]])
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), source)
        XCTAssertTrue(model.documents.isEmpty)

        XCTAssertTrue(model.openFile(file))
        XCTAssertEqual(model.selectedDocument?.content, source)
        XCTAssertEqual(model.selectedDocument?.isDirty, false)
    }

    func testTextEditAfterIndentAlsoWaitsForExplicitSave() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("BriffJasonTypedAfterFormat-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("data.json")
        let source = #"{"a":1}"#
        try write(source, to: file)
        let model = makeModel()
        XCTAssertTrue(model.openFile(file))
        let id = try XCTUnwrap(model.selectedDocumentID)
        model.setMode(.edit)
        XCTAssertTrue(model.formatSelectedDocument())
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), source)

        let formatted = try XCTUnwrap(model.selectedDocument?.content)
        let edited = formatted.trimmingCharacters(in: .newlines) + "\n\n"
        model.updateSource(for: id, text: edited)
        XCTAssertTrue(model.selectedDocument?.isDirty ?? false)
        try await Task.sleep(for: .milliseconds(900))
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), source)
        XCTAssertEqual(model.saveState, .editing)

        XCTAssertTrue(model.saveSelectedNow())
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), edited)
        XCTAssertEqual(model.saveState, .saved)
    }

    func testOpeningAnotherFilePromptsAndRespectsCancelDiscardAndSave() throws {
        let root = try makeLibrary()
        let alphaURL = root.appendingPathComponent("alpha.json")
        let zetaURL = root.appendingPathComponent("zeta.json")
        let originalAlpha = #"{"name":"Alpha","items":[1,2,3]}"#
        let model = makeModel()
        XCTAssertTrue(model.openFile(alphaURL))
        model.setMode(.edit)
        let alphaID = try XCTUnwrap(model.selectedDocumentID)
        let changedAlpha = #"{"name":"Alpha","pending":true}"#
        model.updateSource(for: alphaID, text: changedAlpha)

        var prompts: [[String]] = []
        var decision: UnsavedChangesDecision = .cancel
        model.unsavedChangesResponder = { names in
            prompts.append(names)
            return decision
        }

        XCTAssertFalse(model.openFile(zetaURL))
        XCTAssertEqual(model.selectedDocument?.url.standardizedFileURL,
                       alphaURL.standardizedFileURL)
        XCTAssertEqual(model.selectedDocument?.content, changedAlpha)
        XCTAssertEqual(try String(contentsOf: alphaURL, encoding: .utf8), originalAlpha)

        decision = .discard
        XCTAssertTrue(model.openFile(zetaURL))
        XCTAssertEqual(model.selectedDocument?.url.standardizedFileURL,
                       zetaURL.standardizedFileURL)
        XCTAssertEqual(try String(contentsOf: alphaURL, encoding: .utf8), originalAlpha)
        model.setMode(.edit)
        let zetaID = try XCTUnwrap(model.selectedDocumentID)
        let changedZeta = #"{"name":"Zeta","pending":true}"#
        model.updateSource(for: zetaID, text: changedZeta)

        decision = .save
        XCTAssertTrue(model.openFile(alphaURL))
        XCTAssertEqual(try String(contentsOf: zetaURL, encoding: .utf8), changedZeta)
        XCTAssertEqual(model.selectedDocument?.url.standardizedFileURL,
                       alphaURL.standardizedFileURL)
        XCTAssertEqual(model.selectedDocument?.content, originalAlpha)
        XCTAssertFalse(model.selectedDocument?.isDirty ?? true)
        XCTAssertEqual(prompts, [["alpha.json"], ["alpha.json"], ["zeta.json"]])
    }

    func testCloseDocumentPromptsToSaveAllDirtyFiles() async throws {
        let root = try makeLibrary()
        let model = makeModel()
        model.openFolder(root)
        await waitForScan(model)
        let alpha = try XCTUnwrap(model.documents.first { $0.relativePath == "alpha.json" })
        let zeta = try XCTUnwrap(model.documents.first { $0.relativePath == "zeta.json" })
        let changedAlpha = #"{"name":"Alpha","savedByClose":true}"#
        let changedZeta = #"{"name":"Zeta","savedByClose":true}"#

        model.setMode(.edit)
        model.updateSource(for: alpha.id, text: changedAlpha)
        model.selectDocument(zeta.id)
        model.setMode(.edit)
        model.updateSource(for: zeta.id, text: changedZeta)
        XCTAssertEqual(model.documents.filter(\.isDirty).count, 2)
        XCTAssertEqual(model.saveState, .editing)

        var prompts: [[String]] = []
        model.unsavedChangesResponder = { names in
            prompts.append(names)
            return .save
        }
        model.closeDocument()

        XCTAssertEqual(prompts.count, 1)
        XCTAssertEqual(prompts.first?.sorted(), ["alpha.json", "zeta.json"])
        XCTAssertEqual(try String(contentsOf: alpha.url, encoding: .utf8), changedAlpha)
        XCTAssertEqual(try String(contentsOf: zeta.url, encoding: .utf8), changedZeta)
        XCTAssertTrue(model.documents.isEmpty)
        XCTAssertEqual(model.saveState, .idle)
    }

    func testClosingWindowAndTerminationPromptForUnsavedChanges() throws {
        let root = try makeLibrary()
        let file = root.appendingPathComponent("alpha.json")
        let original = #"{"name":"Alpha","items":[1,2,3]}"#
        let model = makeModel()
        XCTAssertTrue(model.openFile(file))
        let id = try XCTUnwrap(model.selectedDocumentID)
        model.setMode(.edit)
        let changed = #"{"name":"Alpha","beforeClose":true}"#
        model.updateSource(for: id, text: changed)

        var prompts: [[String]] = []
        var decision: UnsavedChangesDecision = .cancel
        model.unsavedChangesResponder = { names in
            prompts.append(names)
            return decision
        }

        XCTAssertEqual(model.reviewUnsavedChangesForTermination(), .terminateCancel)
        XCTAssertEqual(prompts.count, 1)
        XCTAssertTrue(model.selectedDocument?.isDirty ?? false)
        XCTAssertFalse(model.shouldAllowWindowClose())
        XCTAssertEqual(prompts.count, 2)
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), original)

        decision = .save
        XCTAssertTrue(model.shouldAllowWindowClose())
        XCTAssertEqual(prompts.count, 3)
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), changed)
        XCTAssertFalse(model.selectedDocument?.isDirty ?? true)

        let discarded = #"{"name":"Alpha","discardMe":true}"#
        model.updateSource(for: id, text: discarded)
        decision = .discard
        XCTAssertTrue(model.shouldAllowWindowClose())
        XCTAssertEqual(prompts.count, 4)
        // The termination that follows the approved window close must not ask
        // a second time, even though the discarded in-memory text is dirty.
        XCTAssertEqual(model.reviewUnsavedChangesForTermination(), .terminateNow)
        XCTAssertEqual(prompts.count, 4)
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), changed)
    }

    func testIndentPrettyPrintsOneLineJSONWithFourSpacesEvenAfterFourSpaceMode() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("BriffJasonOneLine-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("one-line.json")
        let compact = #"{"b":2,"a":[1,2]}"#
        try write(compact, to: file)
        let model = makeModel()
        XCTAssertTrue(model.openFile(file))
        let id = try XCTUnwrap(model.selectedDocumentID)

        XCTAssertFalse(model.canFormatSelectedDocument)
        XCTAssertEqual(model.selectedDocument?.indentation, .compact)
        model.setMode(.edit)
        XCTAssertTrue(model.formatSelectedDocument())
        XCTAssertEqual(model.selectedDocument?.indentation, .four)
        let pretty = try XCTUnwrap(model.selectedDocument?.content)
        XCTAssertEqual(pretty, """
        {
            "b": 2,
            "a": [
                1,
                2
            ]
        }

        """)

        // Compact the source again while the document still remembers that it
        // last used four-space indentation. The next Indent click must still
        // move it to readable four-space multiline JSON.
        model.setMode(.edit)
        model.updateSource(for: id, text: compact)
        XCTAssertEqual(model.selectedDocument?.indentation, .four)
        XCTAssertTrue(model.formatSelectedDocument())
        XCTAssertEqual(model.selectedDocument?.indentation, .four)
        XCTAssertEqual(model.selectedDocument?.content, pretty)
        XCTAssertEqual(model.saveState, .editing)
    }

    func testIndentReformatsTheWholeUglyMultilineDocument() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("BriffJasonUgly-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("ugly.json")
        let ugly = "{\n \"z\":1,\n      \"a\":[1,\n2],\n   \"nested\":{\"deep\":   true}\n}\n"
        try write(ugly, to: file)
        let model = makeModel()
        XCTAssertTrue(model.openFile(file))
        let originalValue = try JSONParser.parse(ugly)

        model.setMode(.edit)
        XCTAssertTrue(model.formatSelectedDocument())
        let formatted = try XCTUnwrap(model.selectedDocument?.content)
        XCTAssertEqual(formatted, """
        {
            "z": 1,
            "a": [
                1,
                2
            ],
            "nested": {
                "deep": true
            }
        }

        """)
        XCTAssertEqual(try JSONParser.parse(formatted), originalValue)
        XCTAssertEqual(model.selectedDocument?.indentation, .four)
    }

    func testFormattingChoiceIsKeptPerDocument() async throws {
        let root = try makeLibrary()
        let model = makeModel()
        model.openFolder(root)
        await waitForScan(model)
        let alpha = try XCTUnwrap(model.documents.first { $0.relativePath == "alpha.json" })
        let zeta = try XCTUnwrap(model.documents.first { $0.relativePath == "zeta.json" })
        model.selectDocument(alpha.id)
        XCTAssertFalse(model.canFormatSelectedDocument)
        model.setMode(.edit)

        XCTAssertTrue(model.formatSelectedDocument())
        XCTAssertEqual(model.selectedDocument?.indentation, .four)

        model.selectDocument(zeta.id)
        XCTAssertEqual(model.selectedDocument?.indentation, .compact)
        XCTAssertEqual(model.formatActionTitle, "Format with 4 spaces")
        XCTAssertFalse(model.canFormatSelectedDocument)

        model.selectDocument(alpha.id)
        XCTAssertEqual(model.selectedDocument?.indentation, .four)
        model.setMode(.edit)
        XCTAssertEqual(model.formatActionTitle, "Format with 2 spaces")
        XCTAssertEqual(model.formatSymbolName, "chevron.left")
    }

    func testFormatIsDisabledForInvalidJSONAndReturnsWhenItBecameValid() throws {
        let root = try makeLibrary()
        let model = makeModel()
        XCTAssertTrue(model.openFile(root.appendingPathComponent("alpha.json")))
        let id = try XCTUnwrap(model.selectedDocumentID)

        model.setMode(.edit)
        model.updateSource(for: id, text: #"{"name":}"#)
        XCTAssertFalse(model.canFormatSelectedDocument)
        XCTAssertFalse(model.formatSelectedDocument())
        XCTAssertEqual(model.selectedDocument?.content, #"{"name":}"#)
        XCTAssertEqual(model.selectedDocument?.indentation, .compact)

        let valid = #"{"name":"Alpha","items":[1,2,3]}"#
        model.updateSource(for: id, text: valid)
        XCTAssertTrue(model.canFormatSelectedDocument)
        XCTAssertTrue(model.formatSelectedDocument())
        XCTAssertEqual(model.selectedDocument?.indentation, .four)
        XCTAssertTrue(try JSONParser.parse(try XCTUnwrap(model.selectedDocument?.content))
            == JSONParser.parse(valid))
        model.setMode(.view)
        XCTAssertFalse(model.canFormatSelectedDocument)
    }

    func testPrintableTextMatchesTheActiveModeAndInvalidViewCannotPrint() throws {
        let root = try makeLibrary()
        let model = makeModel()
        XCTAssertTrue(model.openFile(root.appendingPathComponent("alpha.json")))
        let id = try XCTUnwrap(model.selectedDocumentID)
        let document = try XCTUnwrap(model.selectedDocument)

        XCTAssertTrue(model.canPrintSelectedDocument)
        let viewText = JSONPrinting.printableText(for: document, mode: .view)
        XCTAssertTrue(viewText.contains("Root object"))
        XCTAssertTrue(viewText.contains("name    String    Alpha"))
        XCTAssertTrue(viewText.contains("items    Array    3 items"))
        for punctuation in ["{", "}", "[", "]", "\""] {
            XCTAssertFalse(viewText.contains(punctuation))
        }
        XCTAssertEqual(JSONPrinting.printableText(for: document, mode: .edit), document.content)

        model.setMode(.edit)
        XCTAssertTrue(model.canPrintSelectedDocument)
        model.updateSource(for: id, text: #"{"name":}"#)
        XCTAssertTrue(model.canPrintSelectedDocument, "Edit mode can print the raw source even if invalid")
        XCTAssertEqual(
            JSONPrinting.printableText(for: try XCTUnwrap(model.selectedDocument), mode: .edit),
            #"{"name":}"#
        )
        model.setMode(.view)
        XCTAssertFalse(model.canPrintSelectedDocument)
        XCTAssertEqual(model.mode, .view)

        model.setMode(.edit)
        model.updateSource(for: id, text: #"{"name":"Alpha","items":[1,2,3]}"#)
        XCTAssertTrue(model.canPrintSelectedDocument)
    }

    func testSourceRoundTripBetweenEditAndViewKeepsValidContent() throws {
        let root = try makeLibrary()
        let model = makeModel()
        XCTAssertTrue(model.openFile(root.appendingPathComponent("alpha.json")))
        let id = try XCTUnwrap(model.selectedDocumentID)
        let edited = #"{"name":"Alpha","tabs":[],"nested":{"ok":true}}"#

        model.setMode(.edit)
        model.updateSource(for: id, text: edited)
        model.setMode(.view)
        XCTAssertEqual(model.selectedDocument?.content, edited)
        XCTAssertEqual(model.selectedDocument?.parsedValue,
                       try JSONParser.parse(edited))
        XCTAssertEqual(model.mode, .view)

        model.setMode(.edit)
        XCTAssertEqual(model.selectedDocument?.content, edited)
        XCTAssertEqual(model.selectedDocument?.validationError, nil)
    }
}
