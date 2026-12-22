import XCTest

/// Slow, optional visual smoke tests. They are not part of routine iteration;
/// run them only for deployment or when explicitly requested.
final class BriffJasonUITests: XCTestCase {
    private var app: XCUIApplication!

    private static let outputDirectory: URL = {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("BriffJasonUITests-Output", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment["JASON_TEST_SUITE"] = "BriffJason.UITests.\(UUID().uuidString)"
        let isolatedSampleRoot = Self.outputDirectory
            .appendingPathComponent("vault-\(UUID().uuidString)", isDirectory: true)
        let isolatedSampleVault = isolatedSampleRoot
            .appendingPathComponent("Sample Vault", isDirectory: true)
        app.launchEnvironment["JASON_SAMPLE_VAULT_PATH"] = isolatedSampleVault.path
    }

    override func tearDownWithError() throws {
        app?.terminate()
        app = nil
    }

    private func launch(_ arguments: [String] = []) {
        app.launchArguments = arguments
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 15))
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 15))
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func waitFor(_ element: XCUIElement, _ message: String, timeout: TimeInterval = 12) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), message)
    }

    private func waitForDisappearance(_ element: XCUIElement, timeout: TimeInterval = 8) {
        let predicate = NSPredicate(format: "exists == false")
        expectation(for: predicate, evaluatedWith: element)
        waitForExpectations(timeout: timeout)
    }

    private func waitForLabel(_ label: String, on element: XCUIElement, timeout: TimeInterval = 8) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if element.exists && element.label == label { return }
            Thread.sleep(forTimeInterval: 0.12)
        }
        XCTAssertEqual(element.label, label)
    }

    private func cardCount() -> Int {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "file-card-")).count
    }

    private func waitForCardCount(_ expected: Int, timeout: TimeInterval = 10) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if cardCount() == expected { return true }
            Thread.sleep(forTimeInterval: 0.15)
        }
        return cardCount() == expected
    }

    private func shot(_ name: String) {
        let screensDirectory = Self.outputDirectory.appendingPathComponent("screens", isDirectory: true)
        try? FileManager.default.createDirectory(at: screensDirectory, withIntermediateDirectories: true)
        let png = app.windows.firstMatch.screenshot().pngRepresentation
        try? png.write(to: screensDirectory.appendingPathComponent(name + ".png"))
    }

    func testSampleFolderTreeEditingValidationAndFormatControl() throws {
        launch()

        waitFor(element("welcome-view"), "Welcome should appear without a document")
        XCTAssertEqual(element("app-brand").label, "Briff Jason")
        XCTAssertFalse(element("mode-view").isEnabled)
        XCTAssertFalse(element("format-document").isEnabled)
        shot("01-welcome")

        element("welcome-samples").click()
        waitFor(element("file-sidebar"), "The sample folder should show the sidebar")
        XCTAssertTrue(waitForCardCount(7), "The Sample Vault should have seven JSON cards")
        let firstCard = element("file-card-01-welcome.json")
        waitFor(firstCard, "The welcome sample card should exist")
        XCTAssertTrue(firstCard.isSelected)
        waitFor(element("json-tree-view"), "The selected JSON file should open in the tree")
        XCTAssertTrue(element("mode-view").isSelected)
        XCTAssertTrue(element("json-summary").label.contains("Object"))
        XCTAssertFalse(element("format-document").isEnabled,
                       "Indent is Edit-only because it reformats the source text")
        XCTAssertEqual(element("format-document").label, "Format with 4 spaces")
        shot("02-tree")

        // Every container begins expanded: the root toggle offers Collapse.
        let rootToggle = element("json-toggle-root")
        waitFor(rootToggle, "The root container should have a disclosure control")
        waitForLabel("Collapse Root object", on: rootToggle)
        rootToggle.click()
        waitForLabel("Expand Root object", on: rootToggle)
        rootToggle.click()
        waitForLabel("Collapse Root object", on: rootToggle)

        // Search narrows the shelf without leaving the tree.
        let search = element("sidebar-search")
        waitFor(search, "Search should exist")
        search.click()
        search.typeText("unicode")
        XCTAssertTrue(waitForCardCount(1))
        waitFor(element("file-card-06-unicode-and-escapes.json"), "Unicode sample should match")
        element("Clear file filter").click()
        XCTAssertTrue(waitForCardCount(7))

        // Edit is plain JSON source. Its validation lives in the status bar.
        element("mode-edit").click()
        let editor = element("json-editor")
        waitFor(editor, "Pencil should open the plain JSON editor")
        XCTAssertTrue(editor.value is String)
        editor.click()
        app.typeKey("a", modifierFlags: [.command])
        app.typeText("{\"title\": }")
        let validation = element("json-validation-message")
        waitFor(validation, "Invalid JSON should show a status-bar validation message")
        XCTAssertTrue(validation.label.contains("Line 1"))
        XCTAssertTrue(validation.label.contains("JSON error"))
        shot("03-validation")

        element("mode-view").click()
        waitFor(element("json-invalid-view"), "An invalid source in View should be explained inline")
        XCTAssertFalse(element("format-document").isEnabled)
        XCTAssertFalse(element("print-document").isEnabled)
        shot("04-invalid-view")
        element("json-invalid-edit").click()
        waitFor(element("json-editor"), "Go to Edit should return to the source editor")

        // Repair the source, then Format in Edit should be one undoable edit.
        let repaired = "{\"title\":\"Briff Jason\",\"items\":[1,2,3]}"
        app.typeKey("a", modifierFlags: [.command])
        app.typeText(repaired)
        waitForDisappearance(validation)
        let format = element("format-document")
        waitForLabel("Format with 4 spaces", on: format)
        format.click()
        waitForLabel("Format with 2 spaces", on: format)
        let deadline = Date().addingTimeInterval(4)
        while Date() < deadline {
            if let value = element("json-editor").value as? String, value.contains("\n    \"title\"") {
                break
            }
            Thread.sleep(forTimeInterval: 0.12)
        }
        XCTAssertTrue((element("json-editor").value as? String)?.contains("\n    \"title\"") == true)
        app.typeKey("z", modifierFlags: [.command])
        let undoDeadline = Date().addingTimeInterval(4)
        while Date() < undoDeadline {
            if let value = element("json-editor").value as? String, value.contains("\n  \"title\"") {
                break
            }
            Thread.sleep(forTimeInterval: 0.12)
        }
        XCTAssertTrue((element("json-editor").value as? String)?.contains("\n  \"title\"") == true)

        element("mode-view").click()
        waitFor(element("json-tree-view"), "Valid JSON should return to the tree")
        XCTAssertTrue(element("mode-view").isSelected)
        XCTAssertFalse(element("format-document").isEnabled)
        element("save-document").click()
        waitForLabel("All changes saved", on: element("save-status"))
    }

    func testSingleJSONFileRoundTripAndExplicitSave() throws {
        let fixtureDirectory = Self.outputDirectory
            .appendingPathComponent("fixtures", isDirectory: true)
            .appendingPathComponent("run-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: fixtureDirectory, withIntermediateDirectories: true)
        let fixture = fixtureDirectory.appendingPathComponent("Edit UI test.json")
        let original = "{\"title\":\"Edit UI test\",\"items\":[1,2,3]}\n"
        try original.write(to: fixture, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: fixture) }

        launch(["--open-path", fixture.path])
        waitFor(element("json-tree-view"), "A single file supplied on the command line should open")
        XCTAssertFalse(element("file-sidebar").exists)
        XCTAssertTrue(element("mode-view").isSelected)
        shot("10-single-file-tree")

        element("mode-edit").click()
        let editor = element("json-editor")
        waitFor(editor, "The pencil should open the source editor")
        editor.click()
        app.typeKey("a", modifierFlags: [.command])
        let edited = "{\"title\":\"Edit UI test\",\"items\":[1,2,3],\"savedExplicitly\":true}"
        app.typeText(edited)
        XCTAssertFalse(element("json-validation-message").exists)
        waitFor(element("document-dirty-indicator"),
                "The yellow filename asterisk should mark unsaved content")

        element("mode-view").click()
        waitFor(element("json-tree-view"), "Valid edits should appear in the tree")
        XCTAssertEqual(try String(contentsOf: fixture, encoding: .utf8), original,
                       "Switching to View must not write the edited source")
        element("save-document").click()
        waitForLabel("All changes saved", on: element("save-status"))
        waitForDisappearance(element("document-dirty-indicator"))
        let deadline = Date().addingTimeInterval(6)
        var saved = ""
        while Date() < deadline {
            saved = (try? String(contentsOf: fixture, encoding: .utf8)) ?? ""
            if saved == edited { break }
            Thread.sleep(forTimeInterval: 0.15)
        }
        XCTAssertEqual(saved, edited)
        shot("11-edited-tree")
    }
}
