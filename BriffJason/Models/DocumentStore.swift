import Foundation
import UniformTypeIdentifiers

enum JSONFileSupport {
    static let fileExtension = "json"
    static let extensions: Set<String> = [fileExtension]
    static let contentTypes: [UTType] = [.json]

    /// 12 MB is far beyond a normal JSON document and keeps an accidental
    /// selection of a huge data dump from blocking the UI.
    static let maximumFileSize = 12_000_000

    static func isSupported(_ url: URL) -> Bool {
        extensions.contains(url.pathExtension.lowercased())
    }

    /// Folder libraries deliberately list only immediate `.json` files. They do
    /// not recurse into subfolders or read unrelated text formats.
    static func isListedInFolder(_ url: URL) -> Bool {
        url.pathExtension.lowercased() == fileExtension
    }

    static var openPanelContentTypes: [UTType] { contentTypes }
    static var savePanelContentType: UTType { .json }
}

struct DocumentScanResult: Sendable {
    let documents: [JSONDocument]
    let failures: [DocumentLoadFailure]
}

struct DocumentLoadFailure: Sendable {
    let url: URL
    let message: String
}

enum DocumentStoreError: LocalizedError, Sendable {
    case notFound(String)
    case notRegularFile(String)
    case notDirectory(String)
    case unsupportedFile(String)
    case fileTooLarge(String, Int)
    case unreadable(String, String)
    case writeFailed(String, String)

    var errorDescription: String? {
        switch self {
        case .notFound(let name):
            return "“\(name)” no longer exists at that location."
        case .notRegularFile(let name):
            return "“\(name)” isn’t a regular file."
        case .notDirectory(let name):
            return "“\(name)” isn’t a folder."
        case .unsupportedFile(let name):
            return "“\(name)” isn’t a JSON file."
        case .fileTooLarge(let name, let limit):
            let megabytes = Double(limit) / 1_000_000
            return "“\(name)” is larger than the \(megabytes.formatted(.number.precision(.fractionLength(0...1)))) MB limit for one document."
        case .unreadable(let name, let detail):
            return "“\(name)” couldn’t be read. \(detail)"
        case .writeFailed(let name, let detail):
            return "“\(name)” couldn’t be saved. \(detail)"
        }
    }
}

/// All disk access for opening files lives here. It is deliberately free of
/// UI state so it can run off the main actor and be tested with temp folders.
enum DocumentStore {
    static func scanFolder(at folder: URL) throws -> DocumentScanResult {
        let manager = FileManager.default
        var isDirectory: ObjCBool = false
        guard manager.fileExists(atPath: folder.path, isDirectory: &isDirectory) else {
            throw DocumentStoreError.notFound(folder.lastPathComponent)
        }
        guard isDirectory.boolValue else {
            throw DocumentStoreError.notDirectory(folder.lastPathComponent)
        }

        let keys: Set<URLResourceKey> = [.isRegularFileKey, .contentModificationDateKey]
        let entries: [URL]
        do {
            entries = try manager.contentsOfDirectory(
                at: folder,
                includingPropertiesForKeys: Array(keys),
                options: [.skipsHiddenFiles]
            )
        } catch {
            throw DocumentStoreError.unreadable(folder.lastPathComponent,
                                                error.localizedDescription)
        }

        var candidates: [(url: URL, modifiedAt: Date)] = []
        for item in entries where JSONFileSupport.isListedInFolder(item) {
            let values = try? item.resourceValues(forKeys: keys)
            guard values?.isRegularFile == true else {
                continue
            }
            candidates.append((
                url: item.standardizedFileURL,
                modifiedAt: values?.contentModificationDate ?? Date.distantPast
            ))
        }

        candidates.sort {
            $0.url.lastPathComponent.localizedStandardCompare($1.url.lastPathComponent)
                == .orderedAscending
        }

        // Listing is deliberately cheap: the caller shows these placeholders
        // immediately, loads the selected document, then fills in the rest.
        let documents = candidates.map {
            JSONDocument(
                placeholderAt: $0.url,
                relativePath: relativePath(of: $0.url, from: folder),
                modifiedAt: $0.modifiedAt
            )
        }
        return DocumentScanResult(documents: documents, failures: [])
    }

    static func loadDocument(at url: URL, relativeTo root: URL? = nil) throws -> JSONDocument {
        let standardized = url.standardizedFileURL
        let name = standardized.lastPathComponent
        guard FileManager.default.fileExists(atPath: standardized.path) else {
            throw DocumentStoreError.notFound(name)
        }
        guard JSONFileSupport.isSupported(standardized) else {
            throw DocumentStoreError.unsupportedFile(name)
        }

        let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
        let values = try? standardized.resourceValues(forKeys: keys)
        if values?.isRegularFile == false {
            throw DocumentStoreError.notRegularFile(name)
        }
        if let size = values?.fileSize, size > JSONFileSupport.maximumFileSize {
            throw DocumentStoreError.fileTooLarge(name, JSONFileSupport.maximumFileSize)
        }

        let data: Data
        do {
            data = try Data(contentsOf: standardized, options: [.mappedIfSafe])
        } catch {
            throw DocumentStoreError.unreadable(name, error.localizedDescription)
        }

        let text = decode(data: data) ?? ""
        let modified = values?.contentModificationDate ?? Date.distantPast
        let relative = relativePath(of: standardized, from: root)
        return JSONDocument(
            url: standardized,
            relativePath: relative,
            modifiedAt: modified,
            content: text
        )
    }

    /// Writes UTF-8 atomically so a crash halfway through a save cannot leave
    /// a half-written document behind.
    static func save(_ text: String, to url: URL) throws {
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            throw DocumentStoreError.writeFailed(url.lastPathComponent, error.localizedDescription)
        }
    }

    static func relativePath(of url: URL, from root: URL?) -> String {
        guard let root else { return url.lastPathComponent }
        let rootPath = root.standardizedFileURL.path
        let filePath = url.standardizedFileURL.path
        if filePath == rootPath {
            return url.lastPathComponent
        }
        let prefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
        if filePath.hasPrefix(prefix) {
            return String(filePath.dropFirst(prefix.count))
        }
        return url.lastPathComponent
    }

    static func decode(data: Data) -> String? {
        if data.isEmpty { return "" }

        let bytes = [UInt8](data.prefix(4))
        if bytes.starts(with: [0xFF, 0xFE]) || bytes.starts(with: [0xFE, 0xFF]) {
            if let text = String(data: data, encoding: .utf16) { return text }
        }
        if let text = String(data: data, encoding: .utf8) {
            return text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
        }
        // UTF-16 is only safe to try when a BOM identified it above. Without a
        // BOM, an even-length Latin-1 file would otherwise decode as CJK junk.
        if let text = String(data: data, encoding: .isoLatin1) { return text }
        return nil
    }
}
