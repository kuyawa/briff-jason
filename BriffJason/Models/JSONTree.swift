import Foundation

/// A node address made only of child indexes. Indexes, rather than keys, keep
/// duplicate object keys distinct and let the tree use stable identities.
struct JSONPath: Hashable, Sendable {
    let components: [Int]

    static let root = JSONPath(components: [])

    func appending(_ index: Int) -> JSONPath {
        JSONPath(components: components + [index])
    }

    var identifier: String {
        components.isEmpty
            ? "root"
            : "root-" + components.map(String.init).joined(separator: "-")
    }
}

/// One visible row in the flattened tree. The tree renders an array of these
/// inside a LazyVStack instead of recursing through SwiftUI view types.
struct JSONTreeRow: Identifiable, Equatable, Sendable {
    enum LabelKind: Equatable, Sendable {
        case root
        case key
        case index
    }

    let path: JSONPath
    let depth: Int
    let label: String
    let labelKind: LabelKind
    let kind: JSONKind
    let scalarText: String?
    let childCount: Int?
    let isExpanded: Bool

    var id: String { path.identifier }
    var isContainer: Bool { kind.isContainer }

    var countText: String? {
        guard let childCount else { return nil }
        switch kind {
        case .object:
            if childCount == 0 { return "Empty object" }
            return childCount == 1 ? "1 member" : "\(childCount) members"
        case .array:
            if childCount == 0 { return "Empty array" }
            return childCount == 1 ? "1 item" : "\(childCount) items"
        case .string, .number, .boolean, .null:
            return nil
        }
    }

    /// Text for the value side of the row, without JSON punctuation.
    var detailText: String {
        if let scalarText {
            if kind == .string && scalarText.isEmpty { return "Empty string" }
            return scalarText
        }
        return countText ?? kind.displayName
    }

    var accessibleLabel: String {
        let name: String
        switch labelKind {
        case .root: name = label
        case .key: name = label
        case .index: name = "Index \(label)"
        }
        if kind.isContainer {
            return "\(name), \(kind.displayName), \(countText ?? "")"
        }
        let detail = (kind == .string && scalarText?.isEmpty == true)
            ? "Empty string"
            : (scalarText ?? detailText)
        return "\(name), \(kind.displayName), \(detail)"
    }
}

enum JSONTreeOutline {
    /// Flattens the tree. When a container is in `collapsed`, its row remains
    /// visible but its descendants are skipped. An empty set is the all-open
    /// state used whenever a document is opened or selected.
    static func rows(
        for value: JSONValue,
        collapsed: Set<JSONPath> = [],
        limit: Int? = nil
    ) -> [JSONTreeRow] {
        var result: [JSONTreeRow] = []

        func append(
            _ value: JSONValue,
            path: JSONPath,
            depth: Int,
            label: String,
            labelKind: JSONTreeRow.LabelKind
        ) {
            if let limit, result.count >= limit { return }

            let kind = value.kind
            let isContainer = kind.isContainer
            let expanded = isContainer && !collapsed.contains(path)
            let scalarText: String?
            let childCount: Int?

            switch value {
            case .string(let string):
                scalarText = string
                childCount = nil
            case .number(let lexeme):
                scalarText = lexeme
                childCount = nil
            case .boolean(let flag):
                scalarText = flag ? "true" : "false"
                childCount = nil
            case .null:
                scalarText = "null"
                childCount = nil
            case .object(let members):
                scalarText = nil
                childCount = members.count
            case .array(let items):
                scalarText = nil
                childCount = items.count
            }

            result.append(JSONTreeRow(
                path: path,
                depth: depth,
                label: label,
                labelKind: labelKind,
                kind: kind,
                scalarText: scalarText,
                childCount: childCount,
                isExpanded: expanded
            ))

            guard expanded else { return }
            for (offset, child) in value.children.enumerated() {
                if let limit, result.count >= limit { break }
                append(
                    child.value,
                    path: path.appending(offset),
                    depth: depth + 1,
                    label: child.label,
                    labelKind: kind == .object ? .key : .index
                )
            }
        }

        append(
            value,
            path: .root,
            depth: 0,
            label: "Root \(value.kind.displayName.lowercased())",
            labelKind: .root
        )
        return result
    }
}
