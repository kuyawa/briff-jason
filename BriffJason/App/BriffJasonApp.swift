import AppKit
import SwiftUI

@main
@MainActor
struct BriffJasonApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model: AppModel

    init() {
        let environment = ProcessInfo.processInfo.environment
        let defaults: UserDefaults
        if let testSuite = environment["JASON_TEST_SUITE"] {
            let suiteDefaults = UserDefaults(suiteName: testSuite) ?? .standard
            defaults = suiteDefaults
        } else {
            defaults = .standard
        }
        _model = State(initialValue: AppModel(defaults: defaults))
    }

    var body: some Scene {
        Window("Briff Jason", id: "main") {
            RootView(model: model)
                .frame(minWidth: 1000, minHeight: 660)
                .preferredColorScheme(model.theme.colorScheme)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1360, height: 880)
        .windowResizability(.contentMinSize)
        .commands {
            BriffJasonCommands(model: model)
        }
    }
}
