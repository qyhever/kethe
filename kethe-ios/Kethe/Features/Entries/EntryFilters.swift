import SwiftUI
import UniformTypeIdentifiers

struct SharedCSV: Transferable {
    let data: Data
    let name: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { item in item.data }
            .suggestedFileName { $0.name }
    }
}

enum FilterField: String, CaseIterable {
    case date = "日期范围", category = "分类", account = "账户", member = "成员", project = "消费项目", merchant = "商家"

    var symbol: String {
        switch self {
        case .date: "calendar"
        case .category: "square.grid.2x2"
        case .account: "creditcard"
        case .member: "person.2"
        case .project: "briefcase"
        case .merchant: "storefront"
        }
    }

    var expenseOnly: Bool { self == .project || self == .merchant }
    var unrestricted: String { expenseOnly ? "不限" : "全部" }

    var key: WritableKeyPath<EntryFilter, Set<String>>? {
        switch self {
        case .date: nil
        case .category: \.categories
        case .account: \.accounts
        case .member: \.members
        case .project: \.projects
        case .merchant: \.merchants
        }
    }

    func choices(_ options: EntryOptions, filter: EntryFilter) -> [Choice] {
        switch self {
        case .date: []
        case .account: options.accounts.map { Choice(id: $0.id, name: $0.name) }
        case .member: options.members
        case .merchant: options.merchants
        case .project: options.projects
        case .category:
            CategoryTree(options.categories, kind: filter.kind).choices
        }
    }

    func summary(_ filter: EntryFilter, options: EntryOptions?) -> String? {
        guard let key else { return nil }
        var ids = filter[keyPath: key]
        guard !ids.isEmpty else { return nil }
        if self == .category, let options {
            let tree = CategoryTree(options.categories, kind: filter.kind)
            for root in tree.roots where ids.contains(root.id) {
                ids.subtract(tree.children(of: root).map(\.id))
            }
        }
        guard let options, let choice = choices(options, filter: filter).first(where: { ids.contains($0.id) })
        else { return rawValue + " " + String(ids.count) + " 项" }
        let name = self == .category ? (choice.name.components(separatedBy: " / ").last ?? choice.name) : choice.name
        return name + (ids.count > 1 ? " 等 \(ids.count) 项" : "")
    }
}

struct EntryFilters: View {
    let repository: Repository
    let ledger: Ledger
    @State var draft: EntryFilter
    let apply: (EntryFilter, EntryOptions?) -> Void
    let cancel: () -> Void
    @State private var options: EntryOptions?
    @State private var error: String?
    @State private var page: FilterField?
    @State private var expanded: Set<String> = []
    @State private var visible = false
    @FocusState private var typing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .trailing) {
                Color.black.opacity(visible ? 0.29 : 0).ignoresSafeArea()
                    .onTapGesture { close() }.accessibilityHidden(true)
                if visible {
                    panel.frame(width: min(proxy.size.width, min(525, max(290, proxy.size.width * 0.73))))
                        .transition(reduceMotion ? .opacity : .move(edge: .trailing))
                }
            }
        }
        .presentationBackground(.clear)
        .environment(\.timeZone, LedgerTime.zone)
        .environment(\.calendar, LedgerTime.calendar)
        .foregroundStyle(Theme.ink)
        .buttonStyle(.plain)
        .accessibilityAction(.escape) { close() }
        .onAppear { withAnimation(.easeOut(duration: 0.25)) { visible = true } }
        .task { await load() }
    }

    private func close(commit: Bool = false) {
        guard visible else { return }
        typing = false
        withAnimation(.easeOut(duration: 0.2)) {
            visible = false
        } completion: {
            if commit { apply(draft, options) }
            cancel()
        }
    }

    private var panel: some View {
        VStack(spacing: 0) {
            HStack {
                if let page {
                    Button { self.page = nil } label: {
                        Image(systemName: "chevron.left").frame(width: 44, height: 44, alignment: .leading)
                    }.accessibilityLabel("返回筛选").foregroundStyle(Theme.blue)
                    Spacer()
                    Text((page == .date ? "" : "选择") + page.rawValue).bold()
                    Spacer()
                    Button("完成") { self.page = nil }.foregroundStyle(Theme.blue).frame(minHeight: 44)
                } else {
                    Text("筛选").font(.title2.bold())
                    Spacer()
                    Button("重置") {
                        typing = false
                        draft = EntryFilter()
                        draft.select(.year)
                    }.foregroundStyle(Theme.blue).frame(minHeight: 44)
                }
            }.frame(minHeight: 58)
            ScrollView {
                if let page {
                    if page == .date { dates }
                    else if let options { choices(page, options) }
                } else { fields }
            }
            .id(page).scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
            if page == nil {
                Divider()
                if !draft.valid {
                    Text((draft.start ?? .distantPast) >= (draft.end ?? .distantFuture)
                        ? "开始日期不能晚于结束日期" : "请检查金额范围")
                        .font(.footnote).foregroundStyle(.red).padding(.top, 6)
                }
                Button { close(commit: true) } label: {
                    Text("应用筛选").font(.subheadline.bold()).foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(LinearGradient(colors: [Color.blue, Theme.blue],
                                                   startPoint: .leading, endPoint: .trailing), in: Capsule())
                        .shadow(color: Theme.blue.opacity(0.2), radius: 6, y: 3)
                }
                .disabled(!draft.valid).opacity(draft.valid ? 1 : 0.5)
                .padding(.top, 12).padding(.bottom, 18)
            }
        }
        .padding(.horizontal, 20)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 30, bottomLeadingRadius: 30)
                .fill(Theme.surface).ignoresSafeArea()
                .shadow(color: .black.opacity(0.14), radius: 16, x: -12)
        }
        .simultaneousGesture(DragGesture(minimumDistance: 24).onEnded { gesture in
            if gesture.translation.width > 85 && abs(gesture.translation.height) < 60 { close() }
        })
    }

    private var fields: some View {
        VStack(alignment: .leading, spacing: 0) {
            field(.date)
            VStack(alignment: .leading, spacing: 13) {
                heading("流水类型", "arrow.left.arrow.right")
                HStack(spacing: 6) {
                    ForEach(EntryFilter.kinds, id: \.self) { kind in
                        pill(kind?.title ?? "全部", selected: draft.kind == kind) {
                            draft.changeKind(kind, using: options?.categories)
                        }.disabled(options == nil && !draft.categories.isEmpty && kind != nil && kind != .transfer)
                    }
                }
            }.padding(.vertical, 21)
            Divider()
            ForEach(FilterField.allCases.dropFirst(), id: \.self) { field($0) }
            VStack(alignment: .leading, spacing: 13) {
                heading("金额范围", "yensign")
                HStack {
                    amount("最低金额", $draft.minimum)
                    Text("–")
                    amount("最高金额", $draft.maximum)
                }
            }.padding(.vertical, 21)
            if let error {
                Text(error).foregroundStyle(.red)
                Button("重试") { Task { await load() } }.foregroundStyle(Theme.blue).frame(minHeight: 44)
            } else if options == nil { ProgressView() }
        }
    }

    private func heading(_ text: String, _ symbol: String) -> some View {
        HStack(spacing: 9) {
            Image(systemName: symbol).frame(width: 20)
            Text(text).font(.subheadline.bold())
        }.fixedSize(horizontal: true, vertical: false)
    }

    private func field(_ field: FilterField) -> some View {
        let disabled = (field == .category && draft.kind == .transfer) ||
            (field.expenseOnly && (draft.kind == .income || draft.kind == .transfer))
        let selected = field.summary(draft, options: options)
        let date = draft.period == .custom ? draft.dates : draft.period.rawValue
        let fallback = field == .date ? date : field.expenseOnly ? "不限" : "全部" + field.rawValue
        return VStack(spacing: 0) {
            Button { typing = false; page = field } label: {
                HStack(spacing: 4) {
                    heading(field.rawValue, field.symbol).foregroundStyle(Theme.ink)
                    Spacer(minLength: 2)
                    Text(selected ?? fallback).multilineTextAlignment(.trailing).font(.footnote)
                    Image(systemName: "chevron.right").font(.caption)
                }
                .foregroundStyle(selected == nil ? Theme.muted : Theme.blue)
                .padding(.vertical, 21).contentShape(Rectangle())
            }
            .accessibilityIdentifier("filter." + field.rawValue)
            .disabled(disabled || (field != .date && options == nil)).opacity(disabled ? 0.36 : 1)
            Divider()
        }
    }

    private func amount(_ title: String, _ text: Binding<String>) -> some View {
        TextField(title, text: text).keyboardType(.decimalPad).focused($typing)
            .multilineTextAlignment(.center).font(.subheadline).frame(height: 52)
            .background(Theme.canvas, in: RoundedRectangle(cornerRadius: 13))
    }

    private func pill(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.subheadline.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? Color.white : Theme.ink)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(selected ? Theme.blue : Theme.canvas, in: RoundedRectangle(cornerRadius: 13))
        }.accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var dates: some View {
        VStack(spacing: 12) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 2), spacing: 6) {
                ForEach(EntryPeriod.allCases, id: \.self) { period in
                    pill(period.rawValue, selected: period == draft.period) { draft.select(period) }
                }
            }
            if draft.period == .custom {
                dateInput("开始日期", end: false)
                dateInput("结束日期", end: true)
            }
        }.padding(.top, 13)
    }

    private func dateInput(_ title: String, end: Bool) -> some View {
        let date = end ? draft.end?.addingTimeInterval(-1) : draft.start
        return HStack {
            Text(title).font(.footnote)
            Spacer()
            if let date {
                DatePicker(title, selection: Binding(get: { date }, set: { setDate($0, end: end) }),
                           displayedComponents: .date).labelsHidden()
                Button { setDate(nil, end: end) } label: {
                    Image(systemName: "xmark.circle.fill")
                }.accessibilityLabel("清空" + title)
            } else {
                Button("不限") { setDate(Date(), end: end) }.foregroundStyle(Theme.blue).frame(minHeight: 44)
            }
        }
    }

    private func setDate(_ date: Date?, end: Bool) {
        let day = date.flatMap { LedgerTime.calendar.dateInterval(of: .day, for: $0) }
        if end { draft.end = day?.end } else { draft.start = day?.start }
    }

    @ViewBuilder private func choices(_ field: FilterField, _ options: EntryOptions) -> some View {
        if let key = field.key {
            let ids = draft[keyPath: key]
            LazyVStack(spacing: 0) {
                choice(field.unrestricted, checked: ids.isEmpty) { draft[keyPath: key] = [] }
                Divider()
                if field == .category {
                    let tree = CategoryTree(options.categories, kind: draft.kind)
                    ForEach(tree.roots) { root in
                        branch(root, children: tree.children(of: root))
                    }
                } else {
                    ForEach(field.choices(options, filter: draft)) { item in
                        choice(item.name, checked: ids.contains(item.id)) {
                            if ids.contains(item.id) { draft[keyPath: key].remove(item.id) }
                            else { draft[keyPath: key].insert(item.id) }
                        }
                        Divider()
                    }
                }
            }
        }
    }

    private func branch(_ root: Category, children: [Category]) -> some View {
        let open = expanded.contains(root.id)
        let checked = draft.categories.contains(root.id)
        let partial = !checked && children.contains { draft.categories.contains($0.id) }
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                if !children.isEmpty {
                    Button {
                        if open { expanded.remove(root.id) } else { expanded.insert(root.id) }
                    } label: {
                        Image(systemName: open ? "chevron.down" : "chevron.right")
                            .font(.footnote).frame(width: 28, height: 44, alignment: .leading)
                    }.accessibilityLabel((open ? "收起" : "展开") + root.name)
                }
                choice(root.name, checked: checked, partial: partial) { draft.toggle(root) }
            }
            Divider()
            if open {
                ForEach(children) { child in
                    choice(child.name, checked: checked || draft.categories.contains(child.id)) {
                        draft.toggle(root, child: child)
                    }.padding(.leading, 28).background(Theme.canvas.opacity(0.45))
                    Divider()
                }
            }
        }
    }

    private func choice(_ title: String, checked: Bool, partial: Bool = false,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title).font(.subheadline)
                Spacer()
                RoundedRectangle(cornerRadius: 7)
                    .fill(checked || partial ? Theme.blue : Color.clear)
                    .overlay {
                        if checked || partial {
                            Image(systemName: partial ? "minus" : "checkmark").font(.caption.bold()).foregroundStyle(.white)
                        } else { RoundedRectangle(cornerRadius: 7).stroke(Theme.muted.opacity(0.65)) }
                    }.frame(width: 21, height: 21).accessibilityHidden(true)
            }.frame(minHeight: 47).contentShape(Rectangle())
        }
        .accessibilityValue(partial ? "部分选中" : checked ? "已选中" : "未选中")
    }

    private func load() async {
        error = nil
        do {
            let result = try await repository.options(ledger, includeDisabled: true)
            options = result
            let tree = CategoryTree(result.categories, kind: draft.kind)
            if let first = tree.roots.first(where: { !tree.children(of: $0).isEmpty }) {
                expanded.insert(first.id)
            }
            for parent in tree.roots where tree.children(of: parent).contains(where: { draft.categories.contains($0.id) }) {
                expanded.insert(parent.id)
            }
        } catch { self.error = error.localizedDescription }
    }
}
