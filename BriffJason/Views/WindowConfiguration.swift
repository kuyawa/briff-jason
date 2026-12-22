import AppKit
import SwiftUI

/// Applies the small amount of NSWindow configuration SwiftUI does not expose
/// for a hidden-title-bar window: autosaved frame, unified background and no
/// window tabs.
@MainActor
struct WindowConfigurator: NSViewRepresentable {
    let model: AppModel
    let palette: AppPalette

    func makeCoordinator() -> Coordinator {
        Coordinator(model: model)
    }

    func makeNSView(context: Context) -> NSView {
        let view = PassthroughView()
        DispatchQueue.main.async {
            configure(view.window, coordinator: context.coordinator)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            configure(nsView.window, coordinator: context.coordinator)
        }
    }

    private func configure(_ window: NSWindow?, coordinator: Coordinator) {
        guard let window, !coordinator.didConfigure else { return }
        coordinator.didConfigure = true
        coordinator.installCloseButton(on: window)
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.tabbingMode = .disallowed
        window.backgroundColor = NSColor(palette.canvas)
        window.minSize = NSSize(width: 1000, height: 660)
        window.isMovableByWindowBackground = true
        window.collectionBehavior.insert(.fullScreenPrimary)
        if ProcessInfo.processInfo.environment["JASON_TEST_SUITE"] != nil {
            // Keep automated screenshots deterministic and fitting the active
            // display, independent of whatever frame the user last used.
            if let screen = window.screen ?? NSScreen.main ?? NSScreen.screens.first {
                let visible = screen.visibleFrame
                let width = min(1320, visible.width)
                let height = min(850, visible.height)
                let frame = NSRect(
                    x: visible.midX - width / 2,
                    y: visible.midY - height / 2,
                    width: width,
                    height: height
                )
                window.setFrame(frame, display: true)
            }
        } else {
            window.setFrameAutosaveName("BriffJason.MainWindow")
        }
        // Without this the hidden title bar leaves keyboard focus on the first
        // menu button at launch, which draws a bright ring around "Open" before
        // the user has touched anything.
        window.initialFirstResponder = nil
        DispatchQueue.main.async {
            guard !(window.firstResponder is NSTextView) else { return }
            window.makeFirstResponder(nil)
        }
    }

    @MainActor
    final class Coordinator: NSObject {
        let model: AppModel
        var didConfigure = false

        init(model: AppModel) {
            self.model = model
        }

        /// Intercept the title-bar close button before AppKit closes the last
        /// window: a cancelled termination cannot bring that window back.
        func installCloseButton(on window: NSWindow) {
            guard let button = window.standardWindowButton(.closeButton) else { return }
            button.target = self
            button.action = #selector(closeButtonPressed(_:))
        }

        @objc private func closeButtonPressed(_ sender: NSButton) {
            guard model.shouldAllowWindowClose() else { return }
            sender.window?.close()
        }
    }

    private final class PassthroughView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}
