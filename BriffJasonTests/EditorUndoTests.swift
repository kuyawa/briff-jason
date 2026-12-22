import AppKit
import SwiftUI
import XCTest
@testable import BriffJason

@MainActor
final class EditorUndoTests: XCTestCase {
    /// A text view with a private undo manager so the test can run without
    /// showing or focusing a window.
    private final class TestTextView: NSTextView {
        let testUndoManager = UndoManager()

        override var undoManager: UndoManager? { testUndoManager }
    }

    private func makeCoordinator() -> (
        coordinator: JSONEditorView.Coordinator,
        textView: TestTextView,
        scrollView: NSScrollView
    ) {
        let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 640, height: 480))
        let textView = TestTextView(frame: NSRect(x: 0, y: 0, width: 640, height: 480))
        scrollView.documentView = textView
        textView.isEditable = true
        textView.isSelectable = true
        textView.isRichText = false
        textView.allowsUndo = true
        let coordinator = JSONEditorView.Coordinator()
        coordinator.textView = textView
        coordinator.scrollView = scrollView
        textView.delegate = coordinator
        textView.textStorage?.delegate = coordinator
        return (coordinator, textView, scrollView)
    }

    func testExternalFormatReplacementIsOneUndoableEdit() {
        let (coordinator, textView, scrollView) = makeCoordinator()
        let palette = AppPalette(scheme: .light)
        let documentID = UUID()
        let original = #"{"name":"Briff Jason","items":[1,2,3]}"#
        let formatted = """
        {
            "name": "Briff Jason",
            "items": [
                1,
                2,
                3
            ]
        }

        """
        var reportedTexts: [String] = []
        coordinator.onTextChange = { reportedTexts.append($0) }

        coordinator.apply(
            documentID: documentID,
            text: original,
            palette: palette,
            fontSize: 14,
            isActive: false
        )
        XCTAssertEqual(textView.string, original)
        textView.setSelectedRange(NSRange(location: 8, length: 0))
        coordinator.apply(
            documentID: documentID,
            text: formatted,
            palette: palette,
            fontSize: 14,
            isActive: false
        )
        XCTAssertEqual(textView.string, formatted)
        XCTAssertTrue(scrollView.documentView === textView)
        XCTAssertTrue(textView.testUndoManager.canUndo)
        XCTAssertEqual(textView.selectedRange().location, 8,
                       "Formatting should not throw away the caret position")
        XCTAssertTrue(reportedTexts.isEmpty,
                      "The editor should not report a second change for the model's own format")

        textView.testUndoManager.undo()
        XCTAssertEqual(textView.string, original,
                       "Undo after formatting should restore the previous whole-document text")
        XCTAssertEqual(reportedTexts.last, original,
                       "Undo should notify the model so Edit keeps the undone source")
    }

    func testChangingDocumentsResetsTheUndoStack() {
        let (coordinator, textView, _) = makeCoordinator()
        let palette = AppPalette(scheme: .dark)
        let firstID = UUID()
        let secondID = UUID()

        coordinator.apply(
            documentID: firstID,
            text: #"{"one":1}"#,
            palette: palette,
            fontSize: 16,
            isActive: false
        )
        coordinator.apply(
            documentID: firstID,
            text: #"{"one":1,"two":2}"#,
            palette: palette,
            fontSize: 16,
            isActive: false
        )
        XCTAssertTrue(textView.testUndoManager.canUndo)

        coordinator.apply(
            documentID: secondID,
            text: #"{"second":true}"#,
            palette: palette,
            fontSize: 16,
            isActive: false
        )
        XCTAssertEqual(textView.string, #"{"second":true}"#)
        XCTAssertFalse(textView.testUndoManager.canUndo)
    }

    func testUserTypingIsReportedOnceAndTheModelEchoDoesNotReplaceIt() {
        let (coordinator, textView, _) = makeCoordinator()
        let palette = AppPalette(scheme: .light)
        let documentID = UUID()
        var reportedTexts: [String] = []
        coordinator.onTextChange = { reportedTexts.append($0) }

        coordinator.apply(
            documentID: documentID,
            text: "{}",
            palette: palette,
            fontSize: 16,
            isActive: false
        )
        textView.setSelectedRange(NSRange(location: 1, length: 0))
        textView.insertText(#""a": 1"#, replacementRange: NSRange(location: 1, length: 0))

        XCTAssertEqual(textView.string, #"{"a": 1}"#)
        XCTAssertEqual(reportedTexts, [#"{"a": 1}"#])

        // SwiftUI's next update feeds the same model text back to the editor.
        coordinator.apply(
            documentID: documentID,
            text: #"{"a": 1}"#,
            palette: palette,
            fontSize: 16,
            isActive: false
        )
        XCTAssertEqual(textView.string, #"{"a": 1}"#)
        XCTAssertEqual(reportedTexts.count, 1)
        XCTAssertTrue(textView.testUndoManager.canUndo)
    }
}
