import SwiftUI

struct FileSidebarView: View {
    @Bindable var model: AppModel
    let palette: AppPalette

    @FocusState private var searchIsFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            header

            if !model.documents.isEmpty {
                searchField
                    .padding(.horizontal, 14)
                    .padding(.bottom, 12)
            }

            Rectangle()
                .fill(palette.border)
                .frame(height: 1)

            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            footer
        }
        .background(palette.sidebar)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("file-sidebar")
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("FILES")
                        .font(.system(size: 9.5, weight: .bold))
                        .tracking(1.3)
                        .foregroundStyle(palette.muted)

                    Text(countLabel)
                        .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
                        .foregroundStyle(palette.muted)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(palette.field)
                        )
                        .overlay {
                            Capsule(style: .continuous)
                                .strokeBorder(palette.border, lineWidth: 1)
                        }
                        .accessibilityLabel("\(model.filteredDocuments.count) files shown")
                }

                Text(model.libraryTitle)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(palette.text)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 4)

            if model.folderURL != nil {
                SidebarRoundButton(
                    systemName: "arrow.clockwise",
                    label: "Rescan folder",
                    help: "Rescan folder (⌘R)",
                    palette: palette
                ) {
                    model.refreshFolder()
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 17)
        .padding(.bottom, 13)
    }

    private var countLabel: String {
        if model.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "\(model.documents.count)"
        }
        return "\(model.filteredDocuments.count)/\(model.documents.count)"
    }

    private var searchField: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(searchIsFocused ? palette.accent : palette.muted)

            TextField("Filter files…", text: $model.searchText)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(palette.text)
                .focused($searchIsFocused)
                .accessibilityIdentifier("sidebar-search")
                .accessibilityLabel("Filter files")

            if !model.searchText.isEmpty {
                Button {
                    model.searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.faint)
                }
                .buttonStyle(.plain)
                .help("Clear filter")
                .accessibilityLabel("Clear file filter")
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 32)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(palette.field)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(
                    searchIsFocused ? palette.accent.opacity(0.7) : palette.border,
                    lineWidth: searchIsFocused ? 1.2 : 1
                )
        }
        .animation(.easeOut(duration: 0.12), value: searchIsFocused)
    }

    @ViewBuilder
    private var content: some View {
        if model.documents.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.system(size: 23, weight: .light))
                    .foregroundStyle(palette.faint)
                Text("No JSON here")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.textSecondary)
                Text("Try another folder, or add a .json file.")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.muted)
                    .multilineTextAlignment(.center)
            }
            .padding(24)
        } else if model.filteredDocuments.isEmpty {
            VStack(spacing: 9) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 21, weight: .light))
                    .foregroundStyle(palette.faint)
                Text("No files match “\(model.searchText)”")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                Button("Clear Filter") {
                    model.searchText = ""
                }
                .buttonStyle(.plain)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accent)
                .padding(.horizontal, 11)
                .frame(height: 27)
                .background(palette.accentSoft, in: Capsule(style: .continuous))
            }
            .padding(24)
        } else {
            thumbnailList
        }
    }

    private var thumbnailList: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                LazyVStack(spacing: 12) {
                    ForEach(model.filteredDocuments) { document in
                        ThumbnailCard(
                            document: document,
                            isSelected: document.id == model.selectedDocumentID,
                            palette: palette
                        ) {
                            model.selectDocument(document.id)
                        }
                        .id(document.id)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 12)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.automatic)
            .onChange(of: model.selectedDocumentID) { _, newID in
                guard let newID, model.filteredDocuments.contains(where: { $0.id == newID }) else {
                    return
                }
                withAnimation(.easeOut(duration: 0.18)) {
                    proxy.scrollTo(newID, anchor: nil)
                }
            }
        }
    }

    private var footer: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(palette.border)
                .frame(height: 1)

            HStack(spacing: 6) {
                Image(systemName: model.folderURL == nil ? "square.stack" : "folder")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.faint)

                Text(footerPath)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(palette.muted)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(footerPathHelp)

                Spacer(minLength: 4)

                if model.scanFailureCount > 0 {
                    HStack(spacing: 3) {
                        Image(systemName: "exclamationmark.triangle.fill")
                        Text("\(model.scanFailureCount)")
                    }
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.warning)
                    .help("\(model.scanFailureCount) file(s) couldn’t be read")
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 32)
        }
    }

    private var footerPath: String {
        if let folderURL = model.folderURL {
            if folderURL.lastPathComponent == SampleVault.folderName,
               (folderURL.path.contains("/Application Support/Briff Jason/")
                    || folderURL.path.contains("BriffJasonUITests-Output")) {
                return "Sample Vault · built-in JSON"
            }
            return (folderURL.path as NSString).abbreviatingWithTildeInPath
        }
        return "Files from multiple folders"
    }

    private var footerPathHelp: String {
        if let folderURL = model.folderURL {
            return folderURL.path
        }
        return "These files were opened together by dropping them on the window."
    }
}

private struct ThumbnailCard: View {
    let document: JSONDocument
    let isSelected: Bool
    let palette: AppPalette
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                ThumbnailSheet(outline: document.outline,
                               loadState: document.loadState,
                               palette: palette,
                               isSelected: isSelected)
                    .frame(height: 108)
                    .frame(maxWidth: .infinity)
                    .clipped()

                Rectangle()
                    .fill(isSelected ? palette.accent.opacity(0.35) : palette.border)
                    .frame(height: 1)

                HStack(alignment: .center, spacing: 8) {
                    Text(document.relativePath)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(palette.muted)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Spacer(minLength: 4)

                    if document.isDirty {
                        Text("*")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(palette.warning)
                            .accessibilityLabel("Unsaved changes")
                    }

                    if document.isLoading {
                        Image(systemName: "hourglass")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(palette.faint)
                            .padding(.top, 2)
                            .help("Loading document…")
                    } else if document.loadState.failureMessage != nil {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(palette.warning)
                            .padding(.top, 2)
                            .help("Couldn’t read this file")
                    } else {
                        Text(document.structureSummary)
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(document.isValid ? palette.faint : palette.warning)
                            .lineLimit(1)
                            .padding(.top, 2)
                            .help(document.validationError?.diagnostic ?? document.structureSummary)
                    }
                }
                .padding(.horizontal, 11)
                .padding(.top, 8)
                .padding(.bottom, 9)
            }
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isSelected ? palette.cardSelected : (isHovering ? palette.fieldHover : palette.card))
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        isSelected ? palette.accent : (isHovering ? palette.borderStrong : palette.border),
                        lineWidth: isSelected ? 1.5 : 1
                    )
            }
            .shadow(color: isSelected ? palette.accent.opacity(0.18) : .clear,
                    radius: 11, x: 0, y: 4)
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovering = hovering
        }
        .animation(.easeOut(duration: 0.13), value: isHovering)
        .animation(.easeOut(duration: 0.13), value: isSelected)
        .help("Show \(document.fileName) in View")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(document.title), \(document.relativePath)")
        .accessibilityValue(accessibilityValue)
        .accessibilityAddTraits(.isButton)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("file-card-\(document.fileName)")
    }

    private var accessibilityValue: String {
        if document.isLoading {
            return isSelected ? "Selected, loading document" : "Loading document"
        }
        if document.loadState.failureMessage != nil {
            return isSelected ? "Selected, document unavailable" : "Document unavailable"
        }
        let summary = document.validationError?.diagnostic ?? document.structureSummary
        return isSelected ? "Selected, \(summary)" : summary
    }
}

private struct ThumbnailSheet: View {
    let outline: JSONOutline
    let loadState: DocumentLoadState
    let palette: AppPalette
    let isSelected: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            palette.thumbCanvas

            // A very quiet warm edge on the left gives the miniature the feel
            // of a page resting on the sidebar.
            LinearGradient(
                colors: [palette.accent.opacity(isSelected ? 0.08 : 0.035), .clear],
                startPoint: .leading,
                endPoint: .trailing
            )

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    Circle()
                        .fill(rootColor)
                        .frame(width: 4, height: 4)
                    Text("JSON")
                        .font(.system(size: 7, weight: .bold))
                        .tracking(0.9)
                        .foregroundStyle(palette.muted)

                    Spacer()

                    if isSelected {
                        HStack(spacing: 3) {
                            Image(systemName: "eye.fill")
                                .font(.system(size: 7.5, weight: .bold))
                            Text("VIEWING")
                                .font(.system(size: 6.5, weight: .bold))
                                .tracking(0.55)
                        }
                        .foregroundStyle(palette.accent)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2.5)
                        .background(palette.accentSoft, in: Capsule(style: .continuous))
                    }
                }

                Text(outline.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.text)
                    .lineLimit(1)

                if loadState.isLoading {
                    ThumbnailSkeleton(palette: palette)
                } else if loadState.failureMessage != nil {
                    Text("Document unavailable")
                        .font(.system(size: 9.5, weight: .regular))
                        .italic()
                        .foregroundStyle(palette.faint)
                        .padding(.top, 1)
                } else if !outline.isValid {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 4) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 8, weight: .semibold))
                            Text("Invalid JSON")
                                .font(.system(size: 9.3, weight: .semibold))
                        }
                        if let line = outline.errorLine, let column = outline.errorColumn {
                            Text("Line \(line), column \(column)")
                                .font(.system(size: 8.2, weight: .medium, design: .monospaced))
                        }
                    }
                    .foregroundStyle(palette.warning)
                    .padding(.top, 1)
                } else {
                    let shownLines = Array(outline.lines.prefix(2))

                    if shownLines.isEmpty {
                        Text(outline.structureSummary)
                            .font(.system(size: 9.5, weight: .regular))
                            .italic()
                            .foregroundStyle(palette.faint)
                            .padding(.top, 1)
                    } else {
                        VStack(alignment: .leading, spacing: 3) {
                            ForEach(Array(shownLines.enumerated()), id: \.offset) { _, line in
                                ThumbnailLine(line: line, palette: palette)
                            }
                        }
                    }
                }

                Spacer(minLength: 0)

                if loadState == .loaded {
                    HStack(spacing: 4) {
                        Text(outline.isValid ? outline.structureSummary : "Syntax error")
                            .font(.system(size: 7.4, weight: .semibold))
                            .foregroundStyle(outline.isValid ? palette.muted : palette.warning)
                            .lineLimit(1)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2.5)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(palette.field)
                            )
                            .overlay {
                                Capsule(style: .continuous)
                                    .strokeBorder(palette.borderSubtle, lineWidth: 0.8)
                            }
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)
            .padding(.bottom, 9)
        }
    }

    private var rootColor: Color {
        switch outline.rootKind {
        case .object: palette.accent
        case .array: palette.link
        case .string: palette.success
        case .number: palette.warning
        case .boolean: palette.link
        case .null, .invalid: palette.muted
        }
    }
}

private struct ThumbnailSkeleton: View {
    let palette: AppPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(palette.field)
                .frame(width: 196, height: 6)
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(palette.field)
                .frame(width: 142, height: 6)
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(palette.field)
                .frame(width: 172, height: 6)
        }
        .padding(.top, 3)
        .accessibilityHidden(true)
    }
}

private struct ThumbnailLine: View {
    let line: JSONOutline.Line
    let palette: AppPalette

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            if let label = line.label {
                Text(label)
                    .font(.system(size: 8.3, weight: .semibold))
                    .foregroundStyle(palette.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Text(line.text)
                .font(.system(
                    size: 8.3,
                    weight: line.kind.isContainer ? .medium : .regular,
                    design: line.kind == .string ? .default : .monospaced
                ))
                .foregroundStyle(color)
                .lineLimit(1)
        }
        .padding(.leading, CGFloat(min(line.depth, 2)) * 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var color: Color {
        switch line.kind {
        case .string: palette.success
        case .number: palette.warning
        case .boolean: palette.link
        case .object: palette.accent
        case .array: palette.link
        case .null: palette.muted
        }
    }
}

private struct SidebarRoundButton: View {
    let systemName: String
    let label: String
    let help: String
    let palette: AppPalette
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(isHovering ? palette.text : palette.muted)
                .frame(width: 28, height: 28)
                .background {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(isHovering ? palette.hoverWhite : .clear)
                }
                .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.12), value: isHovering)
        .help(help)
        .accessibilityLabel(label)
        .accessibilityIdentifier("sidebar-refresh")
    }
}
