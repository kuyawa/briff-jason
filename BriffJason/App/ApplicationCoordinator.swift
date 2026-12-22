import AppKit

/// Feeds Finder "Open With" documents into the one window's model, including
/// the case where macOS delivers the URL before SwiftUI has attached the view.
@MainActor
final class ExternalOpenCoordinator {
    static let shared = ExternalOpenCoordinator()

    private(set) weak var model: AppModel?
    private var pending: [URL] = []

    private init() {}

    func deliver(_ urls: [URL]) {
        guard let model else {
            pending.append(contentsOf: urls)
            return
        }
        model.openDropped(urls)
    }

    func attach(_ model: AppModel) {
        self.model = model
        guard !pending.isEmpty else { return }
        let urls = pending
        pending = []
        model.openDropped(urls)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func application(_ application: NSApplication, open urls: [URL]) {
        ExternalOpenCoordinator.shared.deliver(urls)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let model = ExternalOpenCoordinator.shared.model else { return .terminateNow }
        return model.reviewUnsavedChangesForTermination()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
