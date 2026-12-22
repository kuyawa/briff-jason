import AppKit
import SwiftUI

/// A native, distraction-reduced JSON source editor.
///
/// AppKit's NSTextView gives us real undo, selection, find, spelling and input
/// method behaviour. The SwiftUI side supplies the model and typography; this
/// wrapper avoids SwiftUI TextEditor's repaint and undo quirks on macOS.
struct JSONEditorView: NSViewRepresentable {
    let documentID: UUID
    let text: String
    let palette: AppPalette
    let fontSize: Int
    let isActive: Bool
    let onTextChange: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = true
        scrollView.backgroundColor = NSColor(palette.canvas)
        scrollView.horizontalScrollElasticity = .none

        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: 720, height: 600))
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude,
                                  height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.heightTracksTextView = false
        textView.textContainer?.containerSize = NSSize(width: 720,
                                                       height: CGFloat.greatestFiniteMagnitude)
        textView.isEditable = true
        textView.isSelectable = true
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.isAutomaticDataDetectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.isGrammarCheckingEnabled = false
        textView.isAutomaticTextCompletionEnabled = false
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.drawsBackground = true
        textView.textContainerInset = NSSize(width: 30, height: 30)
        textView.delegate = context.coordinator
        textView.textStorage?.delegate = context.coordinator
        textView.setAccessibilityIdentifier("json-editor")

        scrollView.documentView = textView

        context.coordinator.scrollView = scrollView
        context.coordinator.textView = textView
        context.coordinator.onTextChange = onTextChange
        context.coordinator.apply(
            documentID: documentID,
            text: text,
            palette: palette,
            fontSize: fontSize,
            isActive: isActive
        )
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.onTextChange = onTextChange
        context.coordinator.apply(
            documentID: documentID,
            text: text,
            palette: palette,
            fontSize: fontSize,
            isActive: isActive
        )
    }

    static func dismantleNSView(_ nsView: NSScrollView, coordinator: Coordinator) {
        nsView.documentView = nil
        coordinator.textView?.delegate = nil
        coordinator.textView?.textStorage?.delegate = nil
        coordinator.textView = nil
        coordinator.scrollView = nil
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate, NSTextStorageDelegate {
        weak var textView: NSTextView?
        weak var scrollView: NSScrollView?
        var onTextChange: (String) -> Void = { _ in }

        private var currentDocumentID: UUID?
        private var styledFontSize = 0
        private var styledDark: Bool?
        private var isProgrammaticChange = false
        private var lastKnownText = ""
        private var isActive = false
        private var hasRequestedInitialFocus = false

        func apply(
            documentID: UUID,
            text: String,
            palette: AppPalette,
            fontSize: Int,
            isActive: Bool
        ) {
            guard let textView, let scrollView else { return }

            let documentChanged = currentDocumentID != documentID
            if documentChanged {
                isProgrammaticChange = true
                textView.string = text
                lastKnownText = text
                currentDocumentID = documentID
                isProgrammaticChange = false

                textView.undoManager?.removeAllActions()
                textView.setSelectedRange(NSRange(location: 0, length: 0))
                scrollView.contentView.scroll(to: .zero)
                scrollView.reflectScrolledClipView(scrollView.contentView)
                styledFontSize = 0
                styledDark = nil
            } else if textView.string != text {
                // The model changed outside typing (the Format control). Use
                // NSTextView's change-notification path so the whole rewrite is
                // a single undoable edit rather than an undo-stack reset.
                replaceProgrammatically(with: text, in: textView, scrollView: scrollView)
            }

            if styledFontSize != fontSize || styledDark != palette.isDark {
                applyStyle(palette: palette, fontSize: fontSize)
                styledFontSize = fontSize
                styledDark = palette.isDark
            }

            let becameActive = isActive && !self.isActive
            self.isActive = isActive
            if !isActive {
                hasRequestedInitialFocus = false
            } else if becameActive || !hasRequestedInitialFocus {
                hasRequestedInitialFocus = true
                requestFocus()
            }
        }

        private func replaceProgrammatically(
            with text: String,
            in textView: NSTextView,
            scrollView: NSScrollView
        ) {
            let oldLength = (textView.string as NSString).length
            let oldSelection = textView.selectedRange()
            let newLength = (text as NSString).length
            let range = NSRange(location: 0, length: oldLength)
            guard textView.string != text,
                  textView.shouldChangeText(in: range, replacementString: text) else {
                return
            }

            textView.breakUndoCoalescing()
            isProgrammaticChange = true
            textView.textStorage?.replaceCharacters(in: range, with: text)
            isProgrammaticChange = false
            lastKnownText = text
            textView.didChangeText()

            if oldSelection.length == oldLength && oldSelection.location == 0 {
                textView.setSelectedRange(NSRange(location: 0, length: newLength))
            } else {
                let location = min(oldSelection.location, newLength)
                let length = min(oldSelection.length, newLength - location)
                textView.setSelectedRange(NSRange(location: location, length: length))
            }
            textView.undoManager?.setActionName("Format JSON")
            scrollView.reflectScrolledClipView(scrollView.contentView)
        }

        private func applyStyle(palette: AppPalette, fontSize: Int) {
            guard let textView, let scrollView else { return }

            let size = CGFloat(fontSize)
            let font = NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineSpacing = size * 0.5
            paragraph.paragraphSpacing = size * 0.18
            paragraph.paragraphSpacingBefore = 0
            let spaceWidth = (" " as NSString).size(withAttributes: [.font: font]).width
            paragraph.defaultTabInterval = spaceWidth * 4
            paragraph.tabStops = (1...12).map {
                NSTextTab(textAlignment: .left, location: spaceWidth * 4 * CGFloat($0))
            }

            let foreground = NSColor(palette.text)
            let attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: foreground,
                .paragraphStyle: paragraph,
                .kern: 0,
            ]

            let undo = textView.undoManager
            undo?.disableUndoRegistration()
            if let storage = textView.textStorage, storage.length > 0 {
                storage.beginEditing()
                storage.setAttributes(attributes, range: NSRange(location: 0, length: storage.length))
                storage.endEditing()
            }
            undo?.enableUndoRegistration()

            textView.font = font
            textView.textColor = foreground
            textView.defaultParagraphStyle = paragraph
            textView.typingAttributes = attributes
            textView.backgroundColor = NSColor(palette.canvas)
            textView.insertionPointColor = NSColor(palette.accent)
            textView.selectedTextAttributes = [
                .backgroundColor: palette.editorSelection,
                .foregroundColor: foreground,
            ]
            textView.textContainerInset = NSSize(width: 30, height: 30)
            scrollView.backgroundColor = NSColor(palette.canvas)
        }

        private func requestFocus() {
            DispatchQueue.main.async { [weak self] in
                self?.focusTextView(attempt: 0)
            }
        }

        private func focusTextView(attempt: Int) {
            guard isActive, let textView else { return }
            if let window = textView.window {
                window.makeFirstResponder(textView)
                return
            }
            guard attempt < 8 else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) { [weak self] in
                self?.focusTextView(attempt: attempt + 1)
            }
        }

        func textDidChange(_ notification: Notification) {
            guard !isProgrammaticChange, let textView = notification.object as? NSTextView else {
                return
            }
            guard textView.string != lastKnownText else { return }
            lastKnownText = textView.string
            onTextChange(textView.string)
        }

        /// Undo changes the text storage without posting NSText.didChange, so
        /// the storage edit callback is the reliable place to keep the model in
        /// sync after a programmatic formatting undo or redo.
        nonisolated func textStorage(
            _ textStorage: NSTextStorage,
            didProcessEditing editedMask: NSTextStorageEditActions,
            range editedRange: NSRange,
            changeInLength delta: Int
        ) {
            MainActor.assumeIsolated {
                handleTextStorageEdit(editedMask)
            }
        }

        private func handleTextStorageEdit(_ editedMask: NSTextStorageEditActions) {
            guard editedMask.contains(.editedCharacters), !isProgrammaticChange,
                  let textView, textView.string != lastKnownText else { return }
            lastKnownText = textView.string
            onTextChange(textView.string)
        }

        func undoManager(for view: NSTextView) -> UndoManager? {
            view.window?.undoManager
        }
    }
}

struct EditorPane: View {
    let model: AppModel
    let document: JSONDocument
    let palette: AppPalette

    var body: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)

            ZStack(alignment: .topLeading) {
                JSONEditorView(
                    documentID: document.id,
                    text: document.content,
                    palette: palette,
                    fontSize: model.fontSize,
                    isActive: model.mode == .edit
                ) { newText in
                    model.updateSource(for: document.id, text: newText)
                }

                if document.content.isEmpty {
                    Text("Start writing JSON…")
                        .font(.system(size: CGFloat(model.fontSize),
                                      weight: .regular,
                                      design: .monospaced))
                        .foregroundStyle(palette.muted.opacity(0.62))
                        .padding(.leading, 30)
                        .padding(.top, 30)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: 920)
            .frame(maxHeight: .infinity)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvas)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("editor-pane")
    }
}
