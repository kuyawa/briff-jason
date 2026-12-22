import SwiftUI

/// The View-mode data browser. It is a native, flattened SwiftUI tree: a
/// LazyVStack renders only visible rows, while values stay as the ordered AST
/// produced by the strict parser. Every container starts expanded.
struct JSONTreeView: View {
    let documentID: UUID
    let value: JSONValue
    let resetToken: UUID
    let palette: AppPalette
    let fontSize: Int

    @State private var collapsed: Set<JSONPath> = []

    var body: some View {
        let rows = JSONTreeOutline.rows(for: value, collapsed: collapsed)
        ScrollView(.vertical) {
            LazyVStack(alignment: .leading, spacing: 1) {
                ForEach(rows) { row in
                    JSONTreeRowView(
                        row: row,
                        palette: palette,
                        fontSize: fontSize
                    ) {
                        toggle(row.path)
                    }
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(palette.canvas)
        .onChange(of: documentID) { _, _ in
            collapsed.removeAll()
        }
        .onChange(of: resetToken) { _, _ in
            collapsed.removeAll()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("json-tree-view")
    }

    private func toggle(_ path: JSONPath) {
        if collapsed.contains(path) {
            collapsed.remove(path)
        } else {
            collapsed.insert(path)
        }
    }
}

private struct JSONTreeRowView: View {
    let row: JSONTreeRow
    let palette: AppPalette
    let fontSize: Int
    let toggle: () -> Void

    @State private var isHovering = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            disclosure

            Text(row.label)
                .font(labelFont)
                .foregroundStyle(labelColor)
                .lineLimit(1)
                .truncationMode(.middle)
                .fixedSize(horizontal: false, vertical: true)

            if row.isContainer {
                containerDetail
            } else {
                scalarValue
            }

            Spacer(minLength: 12)
        }
        .padding(.leading, CGFloat(row.depth) * 22)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, minHeight: 29, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isHovering ? palette.hoverWhite : .clear)
        }
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(row.accessibleLabel)
        .accessibilityIdentifier("json-node-\(row.path.identifier)")
    }

    @ViewBuilder
    private var disclosure: some View {
        if row.isContainer {
            Button(action: toggle) {
                Image(systemName: row.isExpanded ? "chevron.down" : "chevron.right")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(palette.muted)
                    .frame(width: 20, height: 20)
                    .contentShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            }
            .buttonStyle(.plain)
            .help(row.isExpanded ? "Collapse \(row.label)" : "Expand \(row.label)")
            .accessibilityLabel(row.isExpanded ? "Collapse \(row.label)" : "Expand \(row.label)")
            .accessibilityIdentifier("json-toggle-\(row.path.identifier)")
        } else {
            Color.clear
                .frame(width: 20, height: 20)
                .accessibilityHidden(true)
        }
    }

    private var labelFont: Font {
        switch row.labelKind {
        case .root:
            return .system(size: CGFloat(max(11, fontSize - 2)), weight: .bold, design: .monospaced)
        case .key:
            return .system(size: CGFloat(max(12, fontSize - 1)), weight: .medium)
        case .index:
            return .system(size: CGFloat(max(11, fontSize - 2)), weight: .medium, design: .monospaced)
        }
    }

    private var labelColor: Color {
        switch row.labelKind {
        case .root: palette.muted
        case .key: palette.textSecondary
        case .index: palette.faint
        }
    }

    private var containerDetail: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(row.kind.displayName.uppercased())
                .font(.system(size: 9.5, weight: .bold))
                .tracking(0.8)
                .foregroundStyle(containerColor)
                .padding(.horizontal, 6)
                .padding(.vertical, 2.5)
                .background(containerColor.opacity(palette.isDark ? 0.14 : 0.10),
                            in: Capsule(style: .continuous))

            Text(row.countText ?? "")
                .font(.system(size: CGFloat(max(11, fontSize - 3)), weight: .medium))
                .foregroundStyle(palette.muted)
                .lineLimit(1)
        }
    }

    private var containerColor: Color {
        row.kind == .object ? palette.accent : palette.link
    }

    @ViewBuilder
    private var scalarValue: some View {
        if row.kind == .string && (row.scalarText ?? "").isEmpty {
            Text("Empty string")
                .font(.system(size: CGFloat(fontSize), weight: .regular))
                .italic()
                .foregroundStyle(palette.faint)
        } else {
            Text(verbatim: visibleScalar)
                .font(.system(
                    size: CGFloat(fontSize),
                    weight: row.kind == .number ? .medium : .regular,
                    design: row.kind == .string ? .default : .monospaced
                ))
                .foregroundStyle(scalarColor)
                .lineLimit(row.kind == .string ? 6 : 1)
                .truncationMode(.tail)
                .textSelection(.enabled)
                .help(helpText)
        }
    }

    /// Long strings keep a readable preview in the row; the complete value is
    /// available from the hover help and accessibility label.
    private var visibleScalar: String {
        guard let scalar = row.scalarText else { return "" }
        guard row.kind == .string, scalar.count > 360 else { return scalar }
        return String(scalar.prefix(359)).trimmingCharacters(in: .whitespacesAndNewlines) + "…"
    }

    private var helpText: String {
        guard row.kind == .string, let scalar = row.scalarText else { return "" }
        return scalar
    }

    private var scalarColor: Color {
        switch row.kind {
        case .string: palette.success
        case .number: palette.warning
        case .boolean: palette.link
        case .null: palette.muted
        case .object, .array: palette.text
        }
    }
}
