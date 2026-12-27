import Foundation

protocol CategoryNode: Identifiable where ID == String {
    var name: String { get }
    var iconKey: String? { get }
    var svgContent: String? { get }
    var iconColor: String? { get }
    var type: EntryKind? { get }
    var active: Bool { get }
    var children: [Self]? { get }
}

extension Category: CategoryNode {
    var type: EntryKind? { categoryType }
    var active: Bool { isEnabled }
}

extension DirectoryItem: CategoryNode {
    var type: EntryKind? { categoryType }
    var active: Bool { isEnabled == true }
}

// Each response belongs to one ledger. Never merge nodes from different requests.
struct CategoryTree<Node: CategoryNode> {
    let roots: [Node]

    init(_ rows: [Node], kind: EntryKind?) {
        roots = rows.filter { $0.active && ($0.type == .expense || $0.type == .income)
            && (kind == nil || $0.type == kind) }
    }

    func children(of parent: Node) -> [Node] {
        (parent.children ?? []).filter { $0.active && $0.type == parent.type && $0.id != parent.id }
    }

    var initialExpansion: Set<String> {
        Set(roots.filter { !children(of: $0).isEmpty }.prefix(2).map(\.id))
    }

    var choices: [Choice] {
        roots.flatMap { parent in
            [Choice(id: parent.id, name: parent.name)] + children(of: parent).map {
                Choice(id: $0.id, name: parent.name + " / " + $0.name)
            }
        }
    }

    func node(_ id: String) -> Node? {
        for root in roots {
            if root.id == id { return root }
            if let child = children(of: root).first(where: { $0.id == id }) { return child }
        }
        return nil
    }
}
