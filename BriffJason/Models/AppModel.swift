import AppKit
import Foundation
import Observation
import UniformTypeIdentifiers

enum AppTheme: String, CaseIterable, Identifiable, Sendable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    var symbolName: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max"
        case .dark: "moon"
        }
    }

    var next: AppTheme {
        switch self {
        case .system: .light
        case .light: .dark
        case .dark: .system
        }
    }

    var followingName: String { next.displayName }
}

enum ViewMode: String, Sendable {
    case view
    case edit
}

enum SaveState: Equatable, Sendable {
    case idle
    case saved
    case editing
    case saving
    case failed
}

enum UnsavedChangesDecision: Equatable, Sendable {
    case save
    case discard
    case cancel
}

enum AppAlertKind: Equatable, Sendable {
    case message
    case confirmDefaultJSONApp
}

struct AppAlert: Identifiable, Sendable {
    let id = UUID()
    let title: String
    let message: String
    var kind: AppAlertKind = .message
}

@Observable
@MainActor
final class AppModel {
    static let minimumFontSize = 12
    static let maximumFontSize = 24
    static let defaultFontSize = 16

    var documents: [JSONDocument] = []
    var selectedDocumentID: UUID?
    var folderURL: URL?
    var mode: ViewMode = .view
    var theme: AppTheme
    var fontSize: Int
    var isFileSidebarVisible = true
    var searchText = ""
    var isLoadingFolder = false
    var alert: AppAlert?
    var saveState: SaveState = .idle
    var scanFailureCount = 0
    /// Tests can replace the modal Save / Don't Save / Cancel prompt. A nil
    /// responder uses the standard macOS alert in the real app.
    @ObservationIgnored var unsavedChangesResponder: (([String]) -> UnsavedChangesDecision)?
    /// Changes whenever a document is opened or selected so the tree can reset
    /// its expansion state to all-open, even when the same document is chosen again.
    var treeResetToken = UUID()

    private let defaults: UserDefaults
    private let launchArguments: [String]
    private var didBootstrap = false
    private var scanTask: Task<Void, Never>?
    private var scanToken: UUID?
    private var isSettingDefaultJSONApp = false
    @ObservationIgnored private var isTerminationInProgress = false
    @ObservationIgnored private var isWindowCloseApproved = false

    private enum DefaultsKey {
        static let theme = "BriffJason.appearance"
        static let fontSize = "BriffJason.fontSize"
        static let lastFolderPath = "BriffJason.lastFolderPath"
        static let lastFolderSelectionPath = "BriffJason.lastFolderSelectionPath"
        static let lastSingleFilePath = "BriffJason.lastSingleFilePath"
        static let lastFolderBookmark = "BriffJason.lastFolderBookmark"
        static let lastSingleFileBookmark = "BriffJason.lastSingleFileBookmark"
    }

    private var securityScopedURLs: [URL] = []

    init(defaults: UserDefaults = .standard, launchArguments: [String]? = nil) {
        self.defaults = defaults
        self.launchArguments = launchArguments ?? CommandLine.arguments
        self.theme = AppTheme(rawValue: defaults.string(forKey: DefaultsKey.theme) ?? "") ?? .system

        let savedSize = defaults.integer(forKey: DefaultsKey.fontSize)
        if savedSize == 0 {
            self.fontSize = Self.defaultFontSize
        } else {
            self.fontSize = min(Self.maximumFontSize, max(Self.minimumFontSize, savedSize))
        }
    }

    // MARK: - Derived state

    var selectedDocument: JSONDocument? {
        guard let selectedDocumentID else { return nil }
        return documents.first { $0.id == selectedDocumentID }
    }

    var isLibraryMode: Bool {
        folderURL != nil || documents.count > 1
    }

    var showsFileSidebar: Bool {
        isLibraryMode && isFileSidebarVisible
    }

    var libraryTitle: String {
        folderURL?.lastPathComponent ?? "Open documents"
    }

    var filteredDocuments: [JSONDocument] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return documents }
        return documents.filter { document in
            document.title.localizedCaseInsensitiveContains(query)
                || document.fileName.localizedCaseInsensitiveContains(query)
                || document.relativePath.localizedCaseInsensitiveContains(query)
                || document.outline.searchableText.localizedCaseInsensitiveContains(query)
        }
    }

    var hasPendingDocumentLoads: Bool {
        documents.contains { $0.isLoading }
    }

    var isSelectedDocumentReady: Bool {
        selectedDocument?.isLoaded == true
    }

    var canDecreaseFontSize: Bool { fontSize > Self.minimumFontSize }
    var canIncreaseFontSize: Bool { fontSize < Self.maximumFontSize }

    var canFormatSelectedDocument: Bool {
        mode == .edit && isSelectedDocumentReady && selectedDocument?.isValid == true
    }

    /// The style the next Indent press will apply. The symbol and label always
    /// describe this next action.
    var nextFormatIndentation: JSONIndentation {
        selectedDocument?.indentation.next ?? .four
    }

    var formatActionTitle: String {
        nextFormatIndentation.actionTitle
    }

    var formatSymbolName: String {
        nextFormatIndentation.symbolName
    }

    /// The toolbar word follows the next action: “Indent” while adding
    /// whitespace, or “Compact” when the next press minifies to one line.
    var formatControlTitle: String {
        nextFormatIndentation == .compact ? "Compact" : "Indent"
    }

    var formatHelpText: String {
        let next = nextFormatIndentation
        let verb = next == .compact ? "compact the whole document" : "pretty-print the whole document"
        return "\(next.actionTitle) — \(verb) (then: \(next.next.currentTitle))"
    }

    var formatAccessibilityValue: String {
        "Next: \(nextFormatIndentation.currentTitle); then: \(nextFormatIndentation.next.currentTitle)"
    }

    var canPrintSelectedDocument: Bool {
        guard let selectedDocument, selectedDocument.isLoaded else { return false }
        return mode == .edit || selectedDocument.isValid
    }

    /// A short, human location line used under the filename in the top bar.
    func locationText(for document: JSONDocument) -> String {
        if let folderURL {
            let parent = (document.relativePath as NSString).deletingLastPathComponent
            if !parent.isEmpty {
                return "\(folderURL.lastPathComponent) › \(parent)"
            }
            return folderURL.lastPathComponent
        }
        if documents.count > 1 {
            return "Multiple files"
        }
        return document.url.deletingLastPathComponent().lastPathComponent
    }

    // MARK: - Launch

    /// Opens a path supplied on the command line (useful for terminal launches
    /// and UI smoke tests): `--open-path <path>` or `--sample`.
    func bootstrap() {
        guard !didBootstrap else { return }
        didBootstrap = true

        if launchArguments.contains("--sample") {
            openSampleVault()
            return
        }
        if let flag = launchArguments.firstIndex(of: "--open-path"),
           flag + 1 < launchArguments.count {
            let path = (launchArguments[flag + 1] as NSString).expandingTildeInPath
            let url = URL(fileURLWithPath: path).standardizedFileURL
            openDropped([url])
            return
        }
        restoreLastContext()
    }

    private func restoreLastContext() {
        let manager = FileManager.default

        if let data = defaults.data(forKey: DefaultsKey.lastSingleFileBookmark),
           let resolved = Self.resolveBookmark(data) {
            let url = resolved.url.standardizedFileURL
            beginAccessingSecurityScopedResource(url)
            var isDirectory: ObjCBool = false
            if manager.fileExists(atPath: url.path, isDirectory: &isDirectory),
               !isDirectory.boolValue,
               JSONFileSupport.isSupported(url),
               openFile(url) {
                return
            }
            defaults.removeObject(forKey: DefaultsKey.lastSingleFileBookmark)
        }

        // Migration from state written before the app was sandboxed.
        if let path = defaults.string(forKey: DefaultsKey.lastSingleFilePath),
           !path.isEmpty {
            let url = URL(fileURLWithPath: path).standardizedFileURL
            var isDirectory: ObjCBool = false
            if manager.fileExists(atPath: url.path, isDirectory: &isDirectory),
               !isDirectory.boolValue,
               JSONFileSupport.isSupported(url) {
                beginAccessingSecurityScopedResource(url)
                if openFile(url) { return }
            }
            defaults.removeObject(forKey: DefaultsKey.lastSingleFilePath)
        }

        if let data = defaults.data(forKey: DefaultsKey.lastFolderBookmark),
           let resolved = Self.resolveBookmark(data) {
            let url = resolved.url.standardizedFileURL
            beginAccessingSecurityScopedResource(url)
            var isDirectory: ObjCBool = false
            if manager.fileExists(atPath: url.path, isDirectory: &isDirectory),
               isDirectory.boolValue {
                let selection = defaults.string(forKey: DefaultsKey.lastFolderSelectionPath)
                    .map { URL(fileURLWithPath: $0) }
                openFolder(url, selecting: selection)
                return
            }
            defaults.removeObject(forKey: DefaultsKey.lastFolderBookmark)
        }

        // Migration from state written before the app was sandboxed.
        if let path = defaults.string(forKey: DefaultsKey.lastFolderPath),
           !path.isEmpty {
            let url = URL(fileURLWithPath: path).standardizedFileURL
            var isDirectory: ObjCBool = false
            if manager.fileExists(atPath: url.path, isDirectory: &isDirectory),
               isDirectory.boolValue {
                let selection = defaults.string(forKey: DefaultsKey.lastFolderSelectionPath)
                    .map { URL(fileURLWithPath: $0) }
                beginAccessingSecurityScopedResource(url)
                openFolder(url, selecting: selection)
                return
            }
        }

        clearRememberedContext()
    }

    private func rememberSingleFile(_ url: URL) {
        let file = url.standardizedFileURL
        defaults.set(file.path, forKey: DefaultsKey.lastSingleFilePath)
        defaults.set(file.deletingLastPathComponent().path, forKey: DefaultsKey.lastFolderPath)
        defaults.removeObject(forKey: DefaultsKey.lastFolderSelectionPath)
        if let bookmark = Self.bookmarkData(for: file) {
            defaults.set(bookmark, forKey: DefaultsKey.lastSingleFileBookmark)
        } else {
            defaults.removeObject(forKey: DefaultsKey.lastSingleFileBookmark)
        }
        defaults.removeObject(forKey: DefaultsKey.lastFolderBookmark)
    }

    private func rememberFolder(_ folder: URL, selecting document: JSONDocument?) {
        let folder = folder.standardizedFileURL
        defaults.set(folder.path, forKey: DefaultsKey.lastFolderPath)
        if let bookmark = Self.bookmarkData(for: folder) {
            defaults.set(bookmark, forKey: DefaultsKey.lastFolderBookmark)
        } else {
            defaults.removeObject(forKey: DefaultsKey.lastFolderBookmark)
        }
        if let document {
            defaults.set(document.url.standardizedFileURL.path,
                         forKey: DefaultsKey.lastFolderSelectionPath)
        } else {
            defaults.removeObject(forKey: DefaultsKey.lastFolderSelectionPath)
        }
        defaults.removeObject(forKey: DefaultsKey.lastSingleFilePath)
        defaults.removeObject(forKey: DefaultsKey.lastSingleFileBookmark)
    }

    private func clearRememberedContext() {
        defaults.removeObject(forKey: DefaultsKey.lastFolderPath)
        defaults.removeObject(forKey: DefaultsKey.lastFolderSelectionPath)
        defaults.removeObject(forKey: DefaultsKey.lastSingleFilePath)
        defaults.removeObject(forKey: DefaultsKey.lastFolderBookmark)
        defaults.removeObject(forKey: DefaultsKey.lastSingleFileBookmark)
    }

    private static func bookmarkData(for url: URL) -> Data? {
        try? url.bookmarkData(
            options: [.withSecurityScope],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
    }

    private static func resolveBookmark(_ data: Data) -> (url: URL, isStale: Bool)? {
        var isStale = false
        do {
            let url = try URL(
                resolvingBookmarkData: data,
                options: [.withSecurityScope],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            )
            return (url, isStale)
        } catch {
            return nil
        }
    }

    private func beginAccessingSecurityScopedResource(_ url: URL) {
        let url = url.standardizedFileURL
        guard !securityScopedURLs.contains(where: {
            $0.standardizedFileURL.path == url.path
        }) else { return }
        if url.startAccessingSecurityScopedResource() {
            securityScopedURLs.append(url)
        }
    }

    private func endAccessingSecurityScopedResources() {
        for url in securityScopedURLs {
            url.stopAccessingSecurityScopedResource()
        }
        securityScopedURLs.removeAll()
    }

    /// Starting point for file panels: the open folder, the current file's
    /// folder, or the last folder the user browsed.
    private var lastUsedDirectoryURL: URL? {
        if let folderURL { return folderURL }
        if let selectedDocument { return selectedDocument.url.deletingLastPathComponent() }
        let manager = FileManager.default
        if let path = defaults.string(forKey: DefaultsKey.lastFolderPath),
           !path.isEmpty {
            var isDirectory: ObjCBool = false
            if manager.fileExists(atPath: path, isDirectory: &isDirectory),
               isDirectory.boolValue {
                return URL(fileURLWithPath: path, isDirectory: true)
            }
        }
        return nil
    }

    // MARK: - Preferences

    func setTheme(_ newTheme: AppTheme) {
        theme = newTheme
        defaults.set(newTheme.rawValue, forKey: DefaultsKey.theme)
    }

    func cycleTheme() {
        setTheme(theme.next)
    }

    func setFontSize(_ newSize: Int) {
        let clamped = min(Self.maximumFontSize, max(Self.minimumFontSize, newSize))
        guard clamped != fontSize else { return }
        fontSize = clamped
        defaults.set(clamped, forKey: DefaultsKey.fontSize)
    }

    func increaseFontSize() { setFontSize(fontSize + 1) }
    func decreaseFontSize() { setFontSize(fontSize - 1) }
    func resetFontSize() { setFontSize(Self.defaultFontSize) }

    func toggleFileSidebar() {
        guard isLibraryMode else { return }
        isFileSidebarVisible.toggle()
    }

    // MARK: - Default JSON app

    /// Called from the Briff Jason menu. Nothing changes until the user
    /// confirms the alert it presents.
    func promptToSetDefaultJSONApp() {
        let extensions = JSONFileSupport.extensions.sorted()
            .map { ".\($0)" }
            .joined(separator: ", ")
        alert = AppAlert(
            title: "Set Briff Jason as the default app?",
            message: "JSON files (\(extensions)) will open in Briff Jason. You can change this later in Finder.",
            kind: .confirmDefaultJSONApp
        )
    }

    func setDefaultJSONApp() {
        guard !isSettingDefaultJSONApp else { return }
        isSettingDefaultJSONApp = true
        let appURL = Bundle.main.bundleURL
        let types = JSONFileSupport.contentTypes
        Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.isSettingDefaultJSONApp = false }
            do {
                for type in types {
                    try await NSWorkspace.shared.setDefaultApplication(at: appURL, toOpen: type)
                }
                self.alert = AppAlert(
                    title: "Default app updated",
                    message: "Briff Jason is now the default app for JSON files."
                )
            } catch {
                self.alert = AppAlert(
                    title: "Couldn’t set the default app",
                    message: "Briff Jason couldn’t become the default app for JSON files. \(error.localizedDescription)"
                )
            }
        }
    }

    // MARK: - Opening

    func openFilePanel() {
        let panel = NSOpenPanel()
        panel.title = "Open JSON File"
        panel.message = "Choose a JSON file to view or edit."
        panel.prompt = "Open"
        panel.allowedContentTypes = JSONFileSupport.openPanelContentTypes
        panel.allowsOtherFileTypes = false
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        if let directory = lastUsedDirectoryURL {
            panel.directoryURL = directory
        }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        _ = openFile(url)
    }

    func openFolderPanel() {
        let panel = NSOpenPanel()
        panel.title = "Open Folder"
        panel.message = "Choose a folder. Its top-level .json files will appear as cards on the left."
        panel.prompt = "Open Folder"
        panel.allowedContentTypes = [.folder]
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        if let directory = lastUsedDirectoryURL {
            panel.directoryURL = directory
        }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        openFolder(url)
    }

    /// Presents a save panel for a new JSON file, starting in the last
    /// folder used if there is one.
    func newDocument() {
        let panel = NSSavePanel()
        panel.title = "New JSON File"
        panel.message = "Choose a name and location for the new file."
        panel.prompt = "Create"
        panel.allowedContentTypes = [JSONFileSupport.savePanelContentType]
        panel.allowsOtherFileTypes = false
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "Untitled.json"
        panel.isExtensionHidden = false
        if let directory = lastUsedDirectoryURL {
            panel.directoryURL = directory
        }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        createNewDocument(at: url)
    }

    /// Creates a JSON document seeded with an empty object and opens it for editing. If the file
    /// belongs to the folder already open, it joins that library; otherwise it
    /// opens as a single file.
    @discardableResult
    func createNewDocument(at rawURL: URL) -> Bool {
        var destination = rawURL.standardizedFileURL
        if destination.pathExtension.isEmpty {
            destination = destination.appendingPathExtension(JSONFileSupport.fileExtension)
        }
        guard JSONFileSupport.isSupported(destination) else {
            presentError("Couldn’t create “\(destination.lastPathComponent)”",
                         "Use a JSON file name ending in .json.")
            return false
        }
        guard confirmLeavingUnsavedChanges() else { return false }
        beginAccessingSecurityScopedResource(destination)

        do {
            try DocumentStore.save("{}", to: destination)
        } catch {
            presentError("Couldn’t create “\(destination.lastPathComponent)”",
                         error.localizedDescription)
            return false
        }

        if let folderURL, Self.fileIsDirectlyInFolder(destination, folderURL) {
            loadFolder(folderURL, selecting: destination, preferredMode: .edit)
        } else {
            guard loadSingleFile(destination) else { return false }
            setMode(.edit)
        }
        return true
    }

    private static func fileIsDirectlyInFolder(_ file: URL, _ folder: URL) -> Bool {
        file.deletingLastPathComponent().standardizedFileURL
            == folder.standardizedFileURL
    }

    func open(url: URL) {
        let standardized = url.standardizedFileURL
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: standardized.path, isDirectory: &isDirectory),
           isDirectory.boolValue {
            openFolder(standardized)
        } else {
            _ = openFile(standardized)
        }
    }

    func openDropped(_ urls: [URL]) {
        let localURLs = urls.filter(\.isFileURL)
        guard !localURLs.isEmpty else { return }

        if localURLs.count == 1 {
            open(url: localURLs[0])
            return
        }

        for url in localURLs {
            var isDirectory: ObjCBool = false
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory),
               isDirectory.boolValue {
                openFolder(url.standardizedFileURL)
                return
            }
        }

        let jsonFiles = localURLs
            .filter(JSONFileSupport.isSupported)
            .map(\.standardizedFileURL)
        guard !jsonFiles.isEmpty else {
            presentError("Nothing to open",
                         "Drop a JSON file or a folder of JSON files.")
            return
        }

        let parents = Set(jsonFiles.map { $0.deletingLastPathComponent().path })
        if parents.count == 1, let parent = jsonFiles.first?.deletingLastPathComponent() {
            openFolder(parent, selecting: jsonFiles[0])
        } else {
            openScatteredFiles(jsonFiles)
        }
    }

    @discardableResult
    func openFile(_ url: URL) -> Bool {
        guard confirmLeavingUnsavedChanges() else { return false }
        return loadSingleFile(url)
    }

    private func loadSingleFile(_ url: URL) -> Bool {
        cancelScan()
        beginAccessingSecurityScopedResource(url)
        do {
            let document = try DocumentStore.loadDocument(at: url, relativeTo: nil)
            documents = [document]
            folderURL = nil
            selectedDocumentID = document.id
            mode = .view
            searchText = ""
            scanFailureCount = 0
            saveState = .saved
            treeResetToken = UUID()
            rememberSingleFile(document.url)
            return true
        } catch {
            presentError("Couldn’t open “\(url.lastPathComponent)”", error.localizedDescription)
            return false
        }
    }

    func openFolder(
        _ url: URL,
        selecting preferredSelection: URL? = nil,
        keepViewState: Bool = false,
        preferredMode: ViewMode? = nil
    ) {
        guard confirmLeavingUnsavedChanges() else { return }
        loadFolder(
            url,
            selecting: preferredSelection,
            keepViewState: keepViewState,
            preferredMode: preferredMode
        )
    }

    private func loadFolder(
        _ url: URL,
        selecting preferredSelection: URL? = nil,
        keepViewState: Bool = false,
        preferredMode: ViewMode? = nil
    ) {
        cancelScan()
        beginAccessingSecurityScopedResource(url)

        let folder = url.standardizedFileURL
        // A restored Sample Vault may predate newly bundled sample files.
        // Merge those in; existing (possibly edited) files are left alone.
        if SampleVault.isManagedVault(folder) {
            _ = try? SampleVault.prepare()
        }
        let modeAfterLoading = preferredMode ?? (keepViewState ? mode : nil)
        let token = UUID()
        scanToken = token
        isLoadingFolder = true

        scanTask = Task { [weak self] in
            do {
                let result = try await Task.detached(priority: .userInitiated) {
                    try DocumentStore.scanFolder(at: folder)
                }.value

                guard let self, !Task.isCancelled, self.scanToken == token else { return }
                self.applyScan(
                    result,
                    folder: folder,
                    preferredSelection: preferredSelection,
                    preserveSidebarVisibility: keepViewState
                )
                await self.loadFolderDocuments(token: token, preferredMode: modeAfterLoading)
            } catch is CancellationError {
                return
            } catch {
                guard let self, self.scanToken == token else { return }
                self.isLoadingFolder = false
                self.presentError("Couldn’t open “\(folder.lastPathComponent)”",
                                  error.localizedDescription)
            }
        }
    }

    private func applyScan(
        _ result: DocumentScanResult,
        folder: URL,
        preferredSelection: URL?,
        preserveSidebarVisibility: Bool
    ) {
        isLoadingFolder = false
        documents = result.documents
        folderURL = folder
        scanFailureCount = result.failures.count
        searchText = ""
        // A fresh folder opens the shelf; a refresh keeps the user's choice
        // to have tucked the sidebar away.
        if !preserveSidebarVisibility {
            isFileSidebarVisible = true
        }
        treeResetToken = UUID()

        let preferredPath = preferredSelection?.standardizedFileURL.path
        let selected = result.documents.first { $0.url.standardizedFileURL.path == preferredPath }
        selectedDocumentID = (selected ?? result.documents.first)?.id
        // Hold off on restoring Edit mode until the first document is loaded.
        mode = .view
        saveState = result.documents.isEmpty ? .idle : .saved
        rememberFolder(folder, selecting: selected ?? result.documents.first)
    }

    /// Loads the selected placeholder first, then fills the rest of the cards
    /// in asynchronously. Selecting a pending card makes it the next one.
    private func loadFolderDocuments(token: UUID, preferredMode: ViewMode?) async {
        var hasShownFirstDocument = false
        while !Task.isCancelled, scanToken == token {
            guard let id = nextPendingDocumentID else { return }
            let loaded = await loadFolderDocument(for: id, token: token)
            guard !Task.isCancelled, scanToken == token else { return }

            if loaded, selectedDocumentID == id, !hasShownFirstDocument {
                mode = preferredMode ?? .view
                hasShownFirstDocument = true
            } else if loaded, selectedDocument?.loadState.failureMessage != nil {
                // The originally selected file couldn't be read. Show the
                // first file that did load rather than leaving a dead pane.
                selectedDocumentID = id
                mode = preferredMode ?? .view
                hasShownFirstDocument = true
            } else if loaded, selectedDocumentID == nil {
                selectedDocumentID = id
                mode = preferredMode ?? .view
                hasShownFirstDocument = true
            }
        }
    }

    private var nextPendingDocumentID: UUID? {
        if let selected = selectedDocument, selected.isLoading {
            return selected.id
        }
        return documents.first { $0.isLoading }?.id
    }

    @discardableResult
    private func loadFolderDocument(for id: UUID, token: UUID) async -> Bool {
        guard let url = documents.first(where: { $0.id == id })?.url else { return false }
        do {
            let loaded = try await Task.detached(priority: .utility) {
                try DocumentStore.loadDocument(at: url, relativeTo: nil)
            }.value
            guard !Task.isCancelled, scanToken == token,
                  let index = documents.firstIndex(where: { $0.id == id }) else { return false }
            documents[index].applyLoaded(loaded)
            return true
        } catch {
            guard !Task.isCancelled, scanToken == token,
                  let index = documents.firstIndex(where: { $0.id == id }) else { return false }
            documents[index].markLoadFailed(error.localizedDescription)
            scanFailureCount += 1
            return false
        }
    }

    private func openScatteredFiles(_ urls: [URL]) {
        guard confirmLeavingUnsavedChanges() else { return }
        cancelScan()
        for url in urls {
            beginAccessingSecurityScopedResource(url)
        }

        var loaded: [JSONDocument] = []
        var failures: [DocumentLoadFailure] = []
        for url in urls {
            do {
                loaded.append(try DocumentStore.loadDocument(at: url, relativeTo: nil))
            } catch {
                failures.append(DocumentLoadFailure(url: url, message: error.localizedDescription))
            }
        }

        guard !loaded.isEmpty else {
            presentError("Couldn’t open the dropped files",
                         failures.first?.message ?? "None of the files could be read.")
            return
        }

        loaded.sort {
            $0.relativePath.localizedStandardCompare($1.relativePath) == .orderedAscending
        }
        // Make duplicate filenames from different folders distinguishable in
        // the sidebar without inventing a common root folder.
        let nameCounts = Dictionary(grouping: loaded, by: \.fileName).mapValues(\.count)
        documents = loaded.map { document in
            guard nameCounts[document.fileName, default: 0] > 1 else { return document }
            let parent = document.url.deletingLastPathComponent().lastPathComponent
            return JSONDocument(
                id: document.id,
                url: document.url,
                relativePath: "\(parent)/\(document.fileName)",
                modifiedAt: document.modifiedAt,
                content: document.content,
                savedContent: document.savedContent
            )
        }
        folderURL = nil
        selectedDocumentID = documents.first?.id
        mode = .view
        searchText = ""
        isFileSidebarVisible = true
        scanFailureCount = failures.count
        saveState = .saved
        treeResetToken = UUID()
        clearRememberedContext()
    }

    func refreshFolder() {
        guard let folderURL else { return }
        let selection = selectedDocument?.url
        openFolder(folderURL, selecting: selection, keepViewState: true)
    }

    func openSampleVault() {
        do {
            let vault = try SampleVault.prepare()
            openFolder(vault)
        } catch {
            presentError("Couldn’t open the Sample Vault", error.localizedDescription)
        }
    }

    func closeDocument() {
        guard confirmLeavingUnsavedChanges() else { return }
        cancelScan()
        endAccessingSecurityScopedResources()
        documents = []
        folderURL = nil
        selectedDocumentID = nil
        mode = .view
        searchText = ""
        scanFailureCount = 0
        saveState = .idle
        treeResetToken = UUID()
    }

    private func cancelScan() {
        scanToken = UUID()
        scanTask?.cancel()
        scanTask = nil
        isLoadingFolder = false
    }

    // MARK: - Selection and mode

    func selectDocument(_ id: UUID) {
        guard let document = documents.first(where: { $0.id == id }) else { return }
        selectedDocumentID = document.id
        mode = .view
        saveState = document.isDirty ? .editing : .saved
        treeResetToken = UUID()
        if folderURL != nil {
            defaults.set(document.url.standardizedFileURL.path,
                         forKey: DefaultsKey.lastFolderSelectionPath)
        }
    }

    func setMode(_ newMode: ViewMode) {
        if newMode == .edit, !isSelectedDocumentReady { return }
        guard newMode != mode else { return }
        mode = newMode
    }

    // MARK: - Editing and saving

    func updateSource(for id: UUID, text: String) {
        guard let index = documents.firstIndex(where: { $0.id == id }) else { return }
        guard documents[index].isLoaded else { return }
        guard documents[index].content != text else { return }

        documents[index].replaceContent(with: text)
        saveState = documents[index].isDirty ? .editing : .saved
    }

    /// Re-emits the whole document with the next indentation style and marks
    /// it dirty. Like typed edits, this remains in memory until explicit Save.
    /// The editor coordinator turns same-document external replacements into
    /// one undoable edit.
    @discardableResult
    func formatSelectedDocument() -> Bool {
        guard mode == .edit,
              let id = selectedDocumentID,
              let index = documents.firstIndex(where: { $0.id == id }),
              documents[index].isLoaded,
              documents[index].isValid else { return false }

        let target: JSONIndentation
        if isSingleLineIndentableJSON(in: index) {
            // A compact web-generated object or array should become readable
            // on the first Indent click, whatever indentation was used last.
            target = .four
        } else {
            target = documents[index].indentation.next
        }
        guard let formatted = try? JSONFormatter.format(
            documents[index].content,
            indentation: target
        ) else { return false }

        documents[index].indentation = target
        if formatted != documents[index].content {
            updateSource(for: id, text: formatted)
        }
        return true
    }

    private func isSingleLineIndentableJSON(in index: Int) -> Bool {
        let content = documents[index].content
        guard content.split(whereSeparator: { $0.isNewline }).count == 1,
              let value = documents[index].parsedValue else { return false }
        switch value {
        case .object(let members):
            return !members.isEmpty
        case .array(let items):
            return !items.isEmpty
        case .string, .number, .boolean, .null:
            return false
        }
    }

    @discardableResult
    func saveSelectedNow() -> Bool {
        guard let id = selectedDocumentID else { return true }
        if self.documents.first(where: { $0.id == id })?.isDirty == true {
            return saveDocument(id)
        }
        saveState = .saved
        return true
    }

    func printDocument() {
        guard canPrintSelectedDocument, let document = selectedDocument else { return }
        _ = JSONPrinting.print(document, mode: mode)
    }

    // MARK: - Unsaved changes

    var hasUnsavedChanges: Bool {
        documents.contains { $0.isDirty }
    }

    /// Asks how to handle dirty documents. A test responder replaces the
    /// blocking NSAlert; the real app uses the standard three-button warning.
    private func askHowToHandleUnsavedChanges() -> UnsavedChangesDecision {
        let names = documents.filter(\.isDirty).map(\.fileName)
        precondition(!names.isEmpty)
        if let unsavedChangesResponder {
            return unsavedChangesResponder(names)
        }

        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = names.count == 1
            ? "Save changes to “\(names[0])”?"
            : "Do you want to save the changes made to \(names.count) documents?"
        alert.informativeText = "Your changes will be lost if you don’t save them."
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Don’t Save")
        switch alert.runModal() {
        case .alertFirstButtonReturn: return .save
        case .alertThirdButtonReturn: return .discard
        default: return .cancel
        }
    }

    /// Resolves all dirty documents before replacing or closing the workspace.
    /// Returns false only for Cancel or a failed save.
    @discardableResult
    func confirmLeavingUnsavedChanges() -> Bool {
        let dirtyIDs = documents.filter(\.isDirty).map(\.id)
        guard !dirtyIDs.isEmpty else { return true }
        switch askHowToHandleUnsavedChanges() {
        case .cancel: return false
        case .discard: return true
        case .save: return saveDocuments(dirtyIDs)
        }
    }

    private func saveDocuments(_ ids: [UUID]) -> Bool {
        for id in ids {
            if !saveDocument(id) { return false }
        }
        return true
    }

    /// Called by the title-bar close-button handler before it closes the window.
    /// Returning true after a discarded decision also approves the app
    /// termination that follows the last window closing.
    func shouldAllowWindowClose() -> Bool {
        if isTerminationInProgress || isWindowCloseApproved { return true }
        guard confirmLeavingUnsavedChanges() else { return false }
        if hasUnsavedChanges { isWindowCloseApproved = true }
        return true
    }

    /// Called from AppKit's termination hook, including Cmd-Q. This covers the
    /// case where the user quits without first closing the window.
    func reviewUnsavedChangesForTermination() -> NSApplication.TerminateReply {
        if isTerminationInProgress || isWindowCloseApproved { return .terminateNow }
        let dirtyIDs = documents.filter(\.isDirty).map(\.id)
        guard !dirtyIDs.isEmpty else { return .terminateNow }
        switch askHowToHandleUnsavedChanges() {
        case .cancel:
            return .terminateCancel
        case .discard:
            isTerminationInProgress = true
            return .terminateNow
        case .save:
            guard saveDocuments(dirtyIDs) else { return .terminateCancel }
            isTerminationInProgress = true
            return .terminateNow
        }
    }

    @discardableResult
    private func saveDocument(_ id: UUID) -> Bool {
        guard let index = documents.firstIndex(where: { $0.id == id }) else { return false }
        let document = documents[index]
        guard document.isDirty else {
            if selectedDocumentID == id { saveState = .saved }
            return true
        }

        if selectedDocumentID == id { saveState = .saving }
        do {
            try DocumentStore.save(document.content, to: document.url)
            if let latest = documents.firstIndex(where: { $0.id == id }) {
                documents[latest].savedContent = document.content
                documents[latest].modifiedAt = Date()
            }
            if selectedDocumentID == id { saveState = .saved }
            return true
        } catch {
            if selectedDocumentID == id { saveState = .failed }
            presentError("Couldn’t save “\(document.fileName)”", error.localizedDescription)
            return false
        }
    }

    // MARK: - Alerts

    func presentError(_ title: String, _ message: String) {
        alert = AppAlert(title: title, message: message)
    }
}
