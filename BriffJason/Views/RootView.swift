import AppKit
import Combine
import SwiftUI

struct RootView: View {
    @Bindable var model: AppModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var isDropTargeted = false

    var body: some View {
        let palette = AppPalette(scheme: colorScheme)

        ZStack {
            palette.canvas
                .ignoresSafeArea()

            VStack(spacing: 0) {
                TopBarView(model: model, palette: palette)

                Group {
                    if model.documents.isEmpty && model.folderURL == nil {
                        WelcomeView(model: model, palette: palette)
                    } else {
                        DocumentWorkspaceView(model: model, palette: palette)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(palette.canvas)
            .background(WindowConfigurator(palette: palette))

            if model.isLoadingFolder {
                FolderLoadingOverlay(palette: palette)
                    .transition(.opacity)
            }

            if isDropTargeted {
                DropTargetOverlay(palette: palette)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.16), value: model.isLoadingFolder)
        .animation(.easeOut(duration: 0.12), value: isDropTargeted)
        .ignoresSafeArea(.container, edges: .top)
        .dropDestination(for: URL.self) { urls, _ in
            model.openDropped(urls)
            return true
        } isTargeted: { targeted in
            isDropTargeted = targeted
        }
        .alert(item: $model.alert) { alert in
            switch alert.kind {
            case .message:
                return Alert(
                    title: Text(alert.title),
                    message: Text(alert.message),
                    dismissButton: .default(Text("OK"))
                )
            case .confirmDefaultJSONApp:
                return Alert(
                    title: Text(alert.title),
                    message: Text(alert.message),
                    primaryButton: .default(Text("Set as Default")) {
                        model.setDefaultJSONApp()
                    },
                    secondaryButton: .cancel(Text("Cancel"))
                )
            }
        }
        .task {
            model.bootstrap()
            ExternalOpenCoordinator.shared.attach(model)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            model.flushAutosave()
        }
        .onDisappear {
            model.flushAutosave()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("root-view")
    }
}

private struct FolderLoadingOverlay: View {
    let palette: AppPalette

    var body: some View {
        ZStack {
            palette.scrim
                .ignoresSafeArea()

            VStack(spacing: 10) {
                ProgressView()
                    .progressViewStyle(.circular)
                    .controlSize(.regular)
                    .tint(palette.accent)

                Text("Reading folder…")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.text)

                Text("Collecting JSON files and building their cards.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(palette.muted)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 22)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(palette.chrome)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(palette.border, lineWidth: 1)
            }
            .shadow(color: palette.shadow, radius: 28, x: 0, y: 14)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Reading folder")
        .accessibilityIdentifier("folder-loading-overlay")
    }
}

private struct DropTargetOverlay: View {
    let palette: AppPalette

    var body: some View {
        ZStack {
            palette.canvas.opacity(palette.isDark ? 0.82 : 0.86)

            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(
                    palette.accent,
                    style: StrokeStyle(lineWidth: 2, dash: [10, 8])
                )
                .padding(16)

            VStack(spacing: 11) {
                ZStack {
                    Circle()
                        .fill(palette.accentSoft)
                        .frame(width: 58, height: 58)
                    Image(systemName: "arrow.down.doc.fill")
                        .font(.system(size: 23, weight: .semibold))
                        .foregroundStyle(palette.accent)
                }

                Text("Drop to open")
                    .font(.system(size: 25, weight: .semibold, design: .serif))
                    .foregroundStyle(palette.text)

                Text("A JSON file or a folder of JSON files")
                    .font(.system(size: 12.5))
                    .foregroundStyle(palette.muted)
            }
            .padding(.horizontal, 36)
            .padding(.vertical, 28)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(palette.chrome)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(palette.border, lineWidth: 1)
            }
            .shadow(color: palette.shadow, radius: 26, x: 0, y: 14)
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Drop a JSON file or folder to open")
        .accessibilityIdentifier("drop-target-overlay")
    }
}
