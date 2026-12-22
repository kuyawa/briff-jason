import Foundation

/// Cheap metadata for a sidebar card and text search, derived from the same
/// strict parse used by the editor and tree view.
struct JSONOutline: Hashable, Sendable {
    enum RootKind: String, Hashable, Sendable {
        case object
        case array
        case string
        case number
        case boolean
        case null
        case invalid

        init(_ kind: JSONKind) {
            switch kind {
            case .object: self = .object
            case .array: self = .array
            case .string: self = .string
            case .number: self = .number
            case .boolean: self = .boolean
            case .null: self = .null
            }
        }

        var displayName: String {
            switch self {
            case .object: "Object"
            case .array: "Array"
            case .string: "String"
            case .number: "Number"
            case .boolean: "Boolean"
            case .null: "Null"
            case .invalid: "Invalid JSON"
            }
        }
    }

    struct Line: Hashable, Sendable {
        let kind: JSONKind
        let depth: Int
        let label: String?
        let text: String
    }

    static let maxLines = 4
    static let maxLineLength = 150

    let title: String
    let isValid: Bool
    let rootKind: RootKind
    /// Direct member count for an object or item count for an array.
    let childCount: Int?
    let lines: [Line]
    let characterCount: Int
    let errorLine: Int?
    let errorColumn: Int?
    let errorMessage: String?

    var structureSummary: String {
        guard isValid else { return "Invalid JSON" }
        switch rootKind {
        case .object:
            guard let childCount else { return "Object" }
            if childCount == 0 { return "Empty object" }
            return childCount == 1 ? "Object · 1 member" : "Object · \(childCount) members"
        case .array:
            guard let childCount else { return "Array" }
            if childCount == 0 { return "Empty array" }
            return childCount == 1 ? "Array · 1 item" : "Array · \(childCount) items"
        case .string, .number, .boolean, .null:
            return rootKind.displayName
        case .invalid:
            return "Invalid JSON"
        }
    }

    var searchableText: String {
        var pieces: [String] = [structureSummary]
        if let errorMessage { pieces.append(errorMessage) }
        for line in lines {
            if let label = line.label { pieces.append(label) }
            pieces.append(line.text)
        }
        return pieces.joined(separator: " ")
    }

    static func make(
        value: JSONValue,
        source: String,
        fallbackTitle: String
    ) -> JSONOutline {
        let kind = RootKind(value.kind)
        let count: Int? = value.kind.isContainer ? value.children.count : nil
        return JSONOutline(
            title: fallbackTitle,
            isValid: true,
            rootKind: kind,
            childCount: count,
            lines: previewLines(from: value),
            characterCount: source.count,
            errorLine: nil,
            errorColumn: nil,
            errorMessage: nil
        )
    }

    static func make(
        error: JSONParseError,
        source: String,
        fallbackTitle: String
    ) -> JSONOutline {
        JSONOutline(
            title: fallbackTitle,
            isValid: false,
            rootKind: .invalid,
            childCount: nil,
            lines: [],
            characterCount: source.count,
            errorLine: error.line,
            errorColumn: error.column,
            errorMessage: error.reason
        )
    }

    private static func previewLines(from value: JSONValue) -> [Line] {
        let dropsRoot = value.kind.isContainer
        let rows = JSONTreeOutline.rows(
            for: value,
            limit: maxLines + (dropsRoot ? 1 : 0)
        )
        let selected = dropsRoot ? Array(rows.dropFirst()) : rows
        let baseDepth = dropsRoot ? 1 : 0

        var lines: [Line] = []
        for row in selected.prefix(maxLines) {
            let rawText = row.isContainer
                ? "\(row.kind.displayName) · \(row.countText ?? "")"
                : row.detailText
            let text = shortened(cleanedLine(rawText))
            guard !text.isEmpty else { continue }
            let label: String?
            switch row.labelKind {
            case .root:
                label = nil
            case .key, .index:
                label = shortened(cleanedLine(row.label))
            }
            lines.append(Line(
                kind: row.kind,
                depth: max(0, row.depth - baseDepth),
                label: label,
                text: text
            ))
        }
        return lines
    }

    private static func cleanedLine(_ text: String) -> String {
        let parts = text.split(whereSeparator: \.isWhitespace)
        if parts.isEmpty { return "" }
        return parts.joined(separator: " ")
    }

    private static func shortened(_ text: String) -> String {
        guard text.count > maxLineLength else { return text }
        return String(text.prefix(maxLineLength - 1)).trimmingCharacters(in: .whitespaces) + "…"
    }
}

/// The result of parsing one source string: either a value and its summary, or
/// the exact diagnostic and an invalid summary. UI never needs to re-parse just
/// to decide whether a tree or an inline error should be shown.
struct JSONAnalysis: Equatable, Sendable {
    let value: JSONValue?
    let error: JSONParseError?
    let outline: JSONOutline

    var isValid: Bool { error == nil }

    static func make(source: String, fallbackTitle: String) -> JSONAnalysis {
        do {
            let value = try JSONParser.parse(source)
            return JSONAnalysis(
                value: value,
                error: nil,
                outline: JSONOutline.make(
                    value: value,
                    source: source,
                    fallbackTitle: fallbackTitle
                )
            )
        } catch let error as JSONParseError {
            return JSONAnalysis(
                value: nil,
                error: error,
                outline: JSONOutline.make(
                    error: error,
                    source: source,
                    fallbackTitle: fallbackTitle
                )
            )
        } catch {
            let parseError = JSONParseError(
                line: 1,
                column: 1,
                reason: "invalid JSON"
            )
            return JSONAnalysis(
                value: nil,
                error: parseError,
                outline: JSONOutline.make(
                    error: parseError,
                    source: source,
                    fallbackTitle: fallbackTitle
                )
            )
        }
    }
}

enum DocumentLoadState: Equatable, Sendable {
    /// The file is listed, but its content and outline are still being read.
    case placeholder
    case loaded
    case failed(String)

    var isLoading: Bool {
        if case .placeholder = self { return true }
        return false
    }

    var failureMessage: String? {
        if case .failed(let message) = self { return message }
        return nil
    }
}

/// One JSON document in the workspace.
struct JSONDocument: Identifiable, Equatable, Sendable {
    let id: UUID
    let url: URL
    let relativePath: String
    var modifiedAt: Date
    var content: String
    var savedContent: String
    var analysis: JSONAnalysis
    var indentation: JSONIndentation = .compact
    var loadState: DocumentLoadState = .loaded
    /// Indent/Compact rewrites are held in memory for preview. Automatic
    /// saves and close/switch flushes must leave the disk file untouched until
    /// the user explicitly saves.
    var hasDeferredFormattingChanges: Bool = false

    var isDirty: Bool { content != savedContent }
    var fileName: String { url.lastPathComponent }
    var title: String { outline.title }
    var isLoading: Bool { loadState.isLoading }
    var isLoaded: Bool { loadState == .loaded }
    var outline: JSONOutline { analysis.outline }
    var parsedValue: JSONValue? { analysis.value }
    var validationError: JSONParseError? { analysis.error }
    var isValid: Bool { analysis.isValid }
    var structureSummary: String { outline.structureSummary }

    init(
        id: UUID = UUID(),
        url: URL,
        relativePath: String,
        modifiedAt: Date,
        content: String,
        savedContent: String? = nil
    ) {
        self.id = id
        self.url = url
        self.relativePath = relativePath
        self.modifiedAt = modifiedAt
        self.content = content
        self.savedContent = savedContent ?? content
        self.analysis = JSONAnalysis.make(
            source: content,
            fallbackTitle: ReadableTitle.from(fileName: url.lastPathComponent)
        )
    }

    /// A lightweight card placeholder created by the shallow folder listing.
    /// No file content is read until the model asks for this document.
    init(placeholderAt url: URL, relativePath: String, modifiedAt: Date) {
        self.init(
            url: url,
            relativePath: relativePath,
            modifiedAt: modifiedAt,
            content: ""
        )
        self.loadState = .placeholder
    }

    mutating func applyLoaded(_ loaded: JSONDocument) {
        modifiedAt = loaded.modifiedAt
        content = loaded.content
        savedContent = loaded.savedContent
        analysis = loaded.analysis
        indentation = loaded.indentation
        loadState = .loaded
        hasDeferredFormattingChanges = false
    }

    mutating func markLoadFailed(_ message: String) {
        loadState = .failed(message)
    }

    mutating func replaceContent(with text: String) {
        guard text != content else { return }
        content = text
        analysis = JSONAnalysis.make(
            source: text,
            fallbackTitle: ReadableTitle.from(fileName: url.lastPathComponent)
        )
    }
}

enum ReadableTitle {
    static func from(fileName: String) -> String {
        let base = (fileName as NSString).deletingPathExtension
        let words = base
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "_", with: " ")
            .split(whereSeparator: \.isWhitespace)
            .map(String.init)
        guard !words.isEmpty else { return base.isEmpty ? "Untitled" : base }
        let joined = words.joined(separator: " ")
        guard let first = joined.first else { return joined }
        return String(first).uppercased() + String(joined.dropFirst())
    }
}
