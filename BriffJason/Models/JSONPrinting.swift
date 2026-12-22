import AppKit
import Foundation

/// Native printing for the two JSON modes. Edit prints the editor's source
/// verbatim; View prints the expanded data tree without JSON punctuation.
enum JSONPrinting {
    static func printableText(for document: JSONDocument, mode: ViewMode) -> String {
        switch mode {
        case .edit:
            return document.content
        case .view:
            guard let value = document.parsedValue else { return document.content }
            return JSONTreeTextRenderer.text(for: value)
        }
    }

    @MainActor
    @discardableResult
    static func print(_ document: JSONDocument, mode: ViewMode) -> Bool {
        let text = printableText(for: document, mode: mode)
        let info = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo.shared
        info.topMargin = 36
        info.bottomMargin = 36
        info.leftMargin = 40
        info.rightMargin = 40
        info.horizontalPagination = .fit
        info.verticalPagination = .automatic
        info.isHorizontallyCentered = true
        info.isVerticallyCentered = false

        let page = info.imageablePageBounds.size
        let width = max(360, page.width)
        let height = max(500, page.height)

        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        textView.minSize = NSSize(width: width, height: 0)
        textView.maxSize = NSSize(width: width, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = []
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.heightTracksTextView = false
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainer?.containerSize = NSSize(
            width: width,
            height: CGFloat.greatestFiniteMagnitude
        )
        textView.textContainerInset = .zero
        textView.isEditable = false
        textView.isSelectable = true
        textView.isRichText = false
        textView.drawsBackground = false
        textView.string = text

        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 3
        paragraph.paragraphSpacing = 1
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 10.5, weight: .regular),
            .foregroundColor: NSColor.black,
            .paragraphStyle: paragraph,
        ]
        if let storage = textView.textStorage {
            storage.beginEditing()
            storage.setAttributes(attributes, range: NSRange(location: 0, length: storage.length))
            storage.endEditing()
        }
        textView.typingAttributes = attributes

        let operation = NSPrintOperation(view: textView, printInfo: info)
        operation.showsPrintPanel = true
        operation.showsProgressPanel = true
        return operation.run()
    }
}

/// Plain-text rendering for printing the View. This mirrors the on-screen
/// flattened tree: hierarchy by indentation, words for types, and no JSON
/// quotation marks or bracket punctuation.
enum JSONTreeTextRenderer {
    static func text(for value: JSONValue) -> String {
        JSONTreeOutline.rows(for: value).map(line(for:)).joined(separator: "\n")
    }

    private static func line(for row: JSONTreeRow) -> String {
        let indent = String(repeating: "    ", count: row.depth)
        let name: String
        switch row.labelKind {
        case .root:
            name = row.label
        case .key:
            name = row.label
        case .index:
            name = "Item \(row.label)"
        }

        if row.isContainer {
            return "\(indent)\(name)    \(row.kind.displayName)    \(row.countText ?? "")"
        }
        let detail = (row.kind == .string && row.scalarText?.isEmpty == true)
            ? "Empty string"
            : (row.scalarText ?? "")
        return "\(indent)\(name)    \(row.kind.displayName)    \(detail)"
    }
}
