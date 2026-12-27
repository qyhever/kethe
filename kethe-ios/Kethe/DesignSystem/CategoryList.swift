import SwiftUI

struct CategoryTile: View {
    let source: String?
    let key: String?
    let kind: EntryKind?
    let color: String?
    let size: CGFloat

    static func symbol(_ key: String?, kind: EntryKind?) -> (name: String, tint: Color) {
        switch key ?? "" {
        case "breakfast": return ("sunrise", .orange)
        case "lunch": return ("takeoutbag.and.cup.and.straw", .orange)
        case "dinner": return ("frying.pan", .orange)
        case "drinks": return ("cup.and.saucer", .orange)
        case "food", "dessert", "snack", "fruit":
            return ("fork.knife", .orange)
        case "transport", "bus", "train", "railway": return ("tram", Theme.blue)
        case "taxi", "fuel", "private-car": return ("car", Theme.blue)
        case "shopping", "shopping-other", "cart", "clothes": return ("bag", .purple)
        case "housing", "rent", "utilities": return ("house", .teal)
        case "entertainment", "movie", "music": return ("headphones", .pink)
        case "salary": return ("creditcard", Theme.blue)
        case "part-time": return ("briefcase", .teal)
        default: return (kind == .income ? "plus.circle" : "tag", Theme.blue)
        }
    }

    var body: some View {
        let icon = Self.symbol(key, kind: kind)
        let rgb = color.flatMap { $0.count == 7 && $0.first == "#" ? Int($0.dropFirst(), radix: 16) : nil }
        let tint = rgb.map { Theme.adaptive($0, $0) } ?? icon.tint
        CategoryGlyph(source: source, fallback: icon.name)
            .font(.system(size: size * 0.51))
            .frame(width: size * 0.58, height: size * 0.58)
            .foregroundStyle(tint).frame(width: size, height: size)
            .background(tint.opacity(0.11), in: RoundedRectangle(cornerRadius: size * 0.35))
            .accessibilityHidden(true)
    }
}

struct CategoryList<Node: CategoryNode>: View {
    let tree: CategoryTree<Node>
    let kind: EntryKind
    @Binding var expanded: Set<String>
    var managing = false
    var toggleManagement: (() -> Void)?
    var move: (([Node], Int, Int) -> Void)?
    var remove: ((Node) -> Void)?
    let select: (Node) -> Void

    var body: some View {
        VStack(spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(kind.title + "分类").font(.title3.bold())
                Text(String(tree.roots.count)).font(.caption).foregroundStyle(Theme.muted)
                Spacer()
                if let toggleManagement {
                    Button(managing ? "完成" : "管理", action: toggleManagement)
                        .frame(minWidth: 44, minHeight: 44).foregroundStyle(Theme.blue)
                }
            }.padding(.horizontal, 2)
            if tree.roots.isEmpty {
                ContentUnavailableView("还没有\(kind.title)分类", systemImage: "tray")
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(tree.roots) { parent in
                        let children = tree.children(of: parent)
                        row(parent, siblings: tree.roots, count: children.count)
                        if expanded.contains(parent.id) {
                            ForEach(children) { child in
                                row(child, siblings: children, count: nil)
                            }
                        }
                    }
                }
                .background(Theme.surface).clipShape(RoundedRectangle(cornerRadius: 23))
            }
        }
        .font(.subheadline).foregroundStyle(Theme.ink).buttonStyle(.plain)
    }

    private func row(_ item: Node, siblings: [Node], count: Int?) -> some View {
        let child = count == nil
        let rowHeight: CGFloat = child ? 51 : 68
        let open = expanded.contains(item.id)
        return HStack(spacing: 0) {
            if child {
                Path { path in
                    path.move(to: CGPoint(x: 17, y: 0))
                    path.addLine(to: CGPoint(x: 17, y: 19))
                    path.addQuadCurve(to: CGPoint(x: 25, y: 26), control: CGPoint(x: 17, y: 26))
                    path.addLine(to: CGPoint(x: 28, y: 26))
                    if item.id != siblings.last?.id {
                        path.move(to: CGPoint(x: 17, y: 18))
                        path.addLine(to: CGPoint(x: 17, y: 52))
                    }
                }.stroke(Theme.muted.opacity(0.25)).frame(width: 34, height: 52)
            }
            Button { select(item) } label: {
                HStack(spacing: 10) {
                    CategoryTile(source: item.svgContent, key: item.iconKey, kind: item.type,
                                 color: item.iconColor, size: child ? 30 : 38)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.name).fontWeight(child ? .regular : .semibold)
                        if let count { Text("\(count) 个子分类").font(.caption).foregroundStyle(Theme.muted) }
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
            }.accessibilityLabel(item.name)
            if managing, let move, let remove, let i = siblings.firstIndex(where: { $0.id == item.id }) {
                if siblings.count > 1 {
                    Menu {
                        if i > 0 { Button("上移") { move(siblings, i, -1) } }
                        if i + 1 < siblings.count { Button("下移") { move(siblings, i, 1) } }
                    } label: { Image(systemName: "line.3.horizontal").frame(width: 44, height: 44) }
                    .accessibilityLabel("排序" + item.name)
                }
                Button { remove(item) } label: {
                    Image(systemName: "minus.circle").foregroundStyle(.red).frame(width: 44, height: 44)
                }.accessibilityLabel("移除" + item.name)
            }
            Button {
                if (count ?? 0) == 0 { select(item) }
                else if open { expanded.remove(item.id) }
                else { expanded.insert(item.id) }
            } label: {
                Image(systemName: (count ?? 0) == 0 ? "chevron.right" : open ? "chevron.up" : "chevron.down")
                    .font(.caption.bold()).foregroundStyle(Theme.muted)
                    .frame(width: 44, height: rowHeight)
                    .padding(.trailing, 8)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(((count ?? 0) == 0 ? "查看" : open ? "收起" : "展开") + item.name)
        }
        .padding(.leading, 15)
        .background(child ? Theme.canvas.opacity(0.43) : Theme.surface)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.line).frame(height: 1).padding(.leading, child && item.id != siblings.last?.id ? 36 : 0)
        }
    }
}
