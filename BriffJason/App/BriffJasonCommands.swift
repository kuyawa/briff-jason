import SwiftUI

@MainActor
struct BriffJasonCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandGroup(after: .appInfo) {
            Button("Set Briff Jason as Default for JSON Files") {
                model.promptToSetDefaultJSONApp()
            }
        }

        CommandGroup(replacing: .newItem) {
            Button("New JSON File…") { model.newDocument() }
                .keyboardShortcut("n", modifiers: .command)
            Button("Open File…") { model.openFilePanel() }
                .keyboardShortcut("o", modifiers: .command)
            Button("Open Folder…") { model.openFolderPanel() }
                .keyboardShortcut("o", modifiers: [.command, .shift])
            Button("Open Sample Vault") { model.openSampleVault() }
            Divider()
            Button("Close Document") { model.closeDocument() }
                .keyboardShortcut("w", modifiers: [.command, .shift])
                .disabled(model.selectedDocument == nil)
        }

        CommandGroup(replacing: .saveItem) {
            Button("Save") { model.saveSelectedNow() }
                .keyboardShortcut("s", modifiers: .command)
                .disabled(!model.isSelectedDocumentReady)
        }

        CommandGroup(replacing: .printItem) {
            Button("Print…") { model.printDocument() }
                .keyboardShortcut("p", modifiers: .command)
                .disabled(!model.canPrintSelectedDocument)
        }

        CommandMenu("View") {
            Button("View") { model.setMode(.view) }
                .keyboardShortcut("1", modifiers: .command)
                .disabled(model.selectedDocument == nil)
            Button("Edit") { model.setMode(.edit) }
                .keyboardShortcut("2", modifiers: .command)
                .disabled(!model.isSelectedDocumentReady)
            Divider()
            Button(model.formatActionTitle) { model.formatSelectedDocument() }
                .disabled(!model.canFormatSelectedDocument)
            Divider()
            Button("Toggle File Sidebar") { model.toggleFileSidebar() }
                .keyboardShortcut("s", modifiers: [.command, .control])
                .disabled(!model.isLibraryMode)
            Button("Refresh Folder") { model.refreshFolder() }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(model.folderURL == nil)
            Divider()
            Button("Smaller Text") { model.decreaseFontSize() }
                .keyboardShortcut("-", modifiers: .command)
                .disabled(!model.canDecreaseFontSize)
            Button("Larger Text") { model.increaseFontSize() }
                .keyboardShortcut("+", modifiers: .command)
                .disabled(!model.canIncreaseFontSize)
            Button("Default Text Size") { model.resetFontSize() }
                .keyboardShortcut("0", modifiers: .command)
            Divider()
            Menu("Appearance") {
                ForEach(AppTheme.allCases) { theme in
                    Button {
                        model.setTheme(theme)
                    } label: {
                        Label(theme.displayName,
                              systemImage: model.theme == theme ? "checkmark" : theme.symbolName)
                    }
                }
            }
        }
    }
}
