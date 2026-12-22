import AppKit
import SwiftUI

struct TopBarView: View {
    let model: AppModel
    let palette: AppPalette

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 10) {
                brand
            }
            .frame(width: model.showsFileSidebar ? AppLayoutMetrics.sidebarToolbarWidth : nil,
                   alignment: .leading)

            if let document = model.selectedDocument {
                verticalRule
                fileIdentity(document)
            }

            Spacer(minLength: 16)

            HStack(spacing: 7) {
                documentActions
                modeSwitch
                fontControls
                themeButton
            }
        }
        .padding(.leading, AppLayoutMetrics.windowControlInset)
        .padding(.trailing, AppLayoutMetrics.toolbarTrailingInset)
        .frame(height: 62)
        .background(palette.chrome)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(palette.border)
                .frame(height: 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("top-bar")
    }

    private var documentActions: some View {
        HStack(spacing: 6) {
            Button {
                model.newDocument()
            } label: {
                documentActionLabel(systemName: "doc.badge.plus", title: "New")
            }
            .buttonStyle(.plain)
            .help("New JSON file (⌘N)")
            .accessibilityLabel("New")
            .accessibilityIdentifier("new-document")

            openMenu

            Button {
                _ = model.saveSelectedNow()
            } label: {
                documentActionLabel(systemName: "square.and.arrow.down", title: "Save")
            }
            .buttonStyle(.plain)
            .disabled(!model.isSelectedDocumentReady)
            .opacity(model.isSelectedDocumentReady ? 1 : 0.34)
            .help("Save (⌘S)")
            .accessibilityLabel("Save")
            .accessibilityIdentifier("save-document")

            Button {
                model.printDocument()
            } label: {
                documentActionLabel(systemName: "printer", title: "Print")
            }
            .buttonStyle(.plain)
            .disabled(!model.isSelectedDocumentReady)
            .opacity(model.isSelectedDocumentReady ? 1 : 0.34)
            .help("Print (⌘P)")
            .accessibilityLabel("Print")
            .accessibilityIdentifier("print-document")

            formatButton
        }
    }

    /// A single chevron whose direction is the width the next press will apply:
    /// right for 4 spaces, left for 2. The tooltip, value, and accessibility
    /// label spell out both the next action and the current indentation.
    private var formatButton: some View {
        Button {
            model.formatSelectedDocument()
        } label: {
            Image(systemName: model.formatSymbolName)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(model.canFormatSelectedDocument ? palette.text.opacity(0.9) : palette.muted)
                .frame(width: 29, height: 29)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(palette.field)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(palette.border, lineWidth: 1)
                }
                .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!model.canFormatSelectedDocument)
        .opacity(model.canFormatSelectedDocument ? 1 : 0.34)
        .help(model.formatHelpText)
        .accessibilityLabel(model.formatActionTitle)
        .accessibilityValue(model.formatAccessibilityValue)
        .accessibilityIdentifier("format-document")
    }

    private func documentActionLabel(
        systemName: String,
        title: String,
        showsChevron: Bool = false
    ) -> some View {
        HStack(spacing: 5) {
            Image(systemName: systemName)
                .font(.system(size: 11.5, weight: .medium))
            Text(title)
                .font(.system(size: 12, weight: .medium))
            if showsChevron {
                Image(systemName: "chevron.down")
                    .font(.system(size: 7.5, weight: .bold))
                    .opacity(0.55)
            }
        }
        .foregroundStyle(palette.text.opacity(0.9))
        .padding(.horizontal, 9)
        .frame(height: 29)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(palette.field)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(palette.border, lineWidth: 1)
        }
        .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .fixedSize()
    }

    private var brand: some View {
        HStack(spacing: 8) {
            Image(nsImage: BrandMarkAsset.image)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: 31, height: 31)
                .accessibilityHidden(true)

            Text("Briff Jason")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(palette.text)
                .fixedSize()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Briff Jason")
        .accessibilityIdentifier("app-brand")
    }

    private var openMenu: some View {
        Menu {
            Button {
                model.openFilePanel()
            } label: {
                Label("Open File…", systemImage: "doc")
            }
            Button {
                model.openFolderPanel()
            } label: {
                Label("Open Folder…", systemImage: "folder")
            }
            Divider()
            Button {
                model.openSampleVault()
            } label: {
                Label("Explore Sample Vault", systemImage: "sparkles")
            }
            if model.selectedDocument != nil {
                Divider()
                Button {
                    model.closeDocument()
                } label: {
                    Label("Close Document", systemImage: "xmark")
                }
            }
        } label: {
            documentActionLabel(systemName: "folder", title: "Open", showsChevron: true)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Open a file, folder, or the Sample Vault")
        .accessibilityLabel("Open")
        .accessibilityIdentifier("open-menu")
    }

    private var verticalRule: some View {
        Rectangle()
            .fill(palette.border)
            .frame(width: 1, height: 24)
            .padding(.horizontal, 1)
    }

    private func fileIdentity(_ document: JSONDocument) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Text(document.fileName)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(palette.text)
                    .lineLimit(1)
                    .truncationMode(.middle)

                if document.isDirty {
                    Circle()
                        .fill(palette.warning)
                        .frame(width: 5, height: 5)
                        .accessibilityLabel("Unsaved changes")
                }
            }

            Text(model.locationText(for: document))
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(palette.muted)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .frame(maxWidth: 188, alignment: .leading)
        .help("\(document.fileName) · \(document.url.path)")
    }

    private var modeSwitch: some View {
        HStack(spacing: 2) {
            TopBarIconButton(
                systemName: "eye",
                accessibilityLabel: "View",
                accessibilityIdentifier: "mode-view",
                help: "View data tree (⌘1)",
                palette: palette,
                title: "View",
                isSelected: model.mode == .view,
                isEnabled: model.selectedDocument != nil
            ) {
                model.setMode(.view)
            }

            TopBarIconButton(
                systemName: "pencil",
                accessibilityLabel: "Edit",
                accessibilityIdentifier: "mode-edit",
                help: "Edit JSON source (⌘2)",
                palette: palette,
                title: "Edit",
                isSelected: model.mode == .edit,
                isEnabled: model.isSelectedDocumentReady
            ) {
                model.setMode(.edit)
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(palette.field)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(palette.border, lineWidth: 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("View mode")
    }

    private var fontControls: some View {
        HStack(spacing: 0) {
            FontStepButton(isIncrease: false, palette: palette,
                           isEnabled: model.selectedDocument != nil && model.canDecreaseFontSize) {
                model.decreaseFontSize()
            }

            Rectangle()
                .fill(palette.border)
                .frame(width: 1, height: 17)

            Text("\(model.fontSize)")
                .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(palette.muted)
                .frame(width: 25)
                .help("Current text size: \(model.fontSize) px")
                .accessibilityLabel("\(model.fontSize) pixels")
                .accessibilityIdentifier("font-size-value")

            Rectangle()
                .fill(palette.border)
                .frame(width: 1, height: 17)

            FontStepButton(isIncrease: true, palette: palette,
                           isEnabled: model.selectedDocument != nil && model.canIncreaseFontSize) {
                model.increaseFontSize()
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(palette.field)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(palette.border, lineWidth: 1)
        }
        .help("Text size: \(model.fontSize) px")
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Text size \(model.fontSize) pixels")
        .accessibilityIdentifier("font-controls")
    }

    private var themeButton: some View {
        TopBarIconButton(
            systemName: model.theme.symbolName,
            accessibilityLabel: "Appearance: \(model.theme.displayName)",
            accessibilityIdentifier: "theme-cycle",
            help: "Appearance: \(model.theme.displayName) — click for \(model.theme.next.displayName)",
            palette: palette
        ) {
            model.cycleTheme()
        }
    }

}

@MainActor
private enum BrandMarkAsset {
    static let image: NSImage = {
        if let url = Bundle.main.url(forResource: "BrandMark", withExtension: "png"),
           let image = NSImage(contentsOf: url) {
            return image
        }
        return NSImage(size: NSSize(width: 256, height: 256))
    }()
}

struct TopBarIconButton: View {
    let systemName: String
    let accessibilityLabel: String
    let accessibilityIdentifier: String
    let help: String
    let palette: AppPalette
    var title: String? = nil
    var isSelected = false
    var isEnabled = true
    var buttonSize = CGSize(width: 32, height: 28)
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: title == nil ? 0 : 5) {
                Image(systemName: systemName)
                    .font(.system(size: title == nil ? 13.2 : 12.2, weight: .semibold))
                if let title {
                    Text(title)
                        .font(.system(size: 11.5, weight: .semibold))
                }
            }
            .foregroundStyle(foreground)
            .padding(.horizontal, title == nil ? 0 : 9)
            .frame(width: title == nil ? buttonSize.width : nil,
                   height: buttonSize.height)
            .background {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(background)
            }
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .fixedSize(horizontal: title != nil, vertical: false)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.34)
        .onHover { hovering in
            isHovering = hovering && isEnabled
        }
        .animation(.easeOut(duration: 0.12), value: isHovering)
        .animation(.easeOut(duration: 0.12), value: isSelected)
        .help(help)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityIdentifier(accessibilityIdentifier)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var foreground: Color {
        if !isEnabled { return palette.muted }
        if isSelected { return palette.onAccent }
        return isHovering ? palette.text : palette.textSecondary
    }

    private var background: Color {
        if !isEnabled { return .clear }
        if isSelected { return palette.accent }
        return isHovering ? palette.hoverWhite : .clear
    }
}

private struct FontStepButton: View {
    let isIncrease: Bool
    let palette: AppPalette
    let isEnabled: Bool
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 1.5) {
                Text("A")
                    .font(.system(size: isIncrease ? 15.5 : 10.5, weight: .semibold, design: .serif))
                Image(systemName: isIncrease ? "plus" : "minus")
                    .font(.system(size: 8, weight: .bold))
                    .offset(y: isIncrease ? 1.5 : 0.6)
            }
            .foregroundStyle(isHovering && isEnabled ? palette.text : palette.textSecondary)
            .frame(width: 37, height: 28)
            .background {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isHovering && isEnabled ? palette.hoverWhite : .clear)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.34)
        .onHover { hovering in
            isHovering = hovering && isEnabled
        }
        .animation(.easeOut(duration: 0.12), value: isHovering)
        .help(isIncrease ? "Larger text (⌘+)" : "Smaller text (⌘−)")
        .accessibilityLabel(isIncrease ? "Larger text" : "Smaller text")
        .accessibilityIdentifier(isIncrease ? "font-increase" : "font-decrease")
    }
}
