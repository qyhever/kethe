import SwiftUI

private enum MainTab: String {
    case home = "首页", chart = "图表", bill = "账单", personal = "我的"

    var icon: String {
        switch self {
        case .home: "house"
        case .chart: "chart.bar"
        case .bill: "list.bullet.rectangle.portrait"
        case .personal: "person"
        }
    }
}

struct MainTabs: View {
    let model: AppModel
    @State private var selected = MainTab.home
    @State private var recording: Ledger?

    var body: some View {
        TabView(selection: $selected) {
            tab(.home) { HomeView(model: model) { selected = .chart } }
            tab(.chart) { report(yearly: false) }
            tab(.bill) { report(yearly: true) }
            tab(.personal) { PersonalView(model: model) { selected = .home } }
        }
        // Replace all ledger-scoped paths and drafts together, keeping the selected tab.
        .id(model.selected)
        .onChange(of: model.selected) { _, _ in recording = nil }
        .sheet(item: $recording) { ledger in
            NavigationStack { EntryEditor(model: model, ledger: ledger, original: nil) }
        }
        .task(id: model.selected) {
            if let ledger = model.selected { await model.prepareOfflineOptions(for: ledger) }
        }
    }

    @ViewBuilder private func report(yearly: Bool) -> some View {
        if let ledger = model.selected {
            ReportView(model: model, ledger: ledger, yearly: yearly)
        } else {
            EmptyLedgerView { Task { await model.reload() } }
        }
    }

    private func tab<Root: View>(_ tab: MainTab, @ViewBuilder root: () -> Root) -> some View {
        NavigationStack {
            root().safeAreaInset(edge: .bottom, spacing: 0) {
                bar.padding(.horizontal, 15).padding(.vertical, 5)
            }
        }
        .toolbar(.hidden, for: .tabBar)
        .tabItem { Label(tab.rawValue, systemImage: tab.icon) }
        .tag(tab)
    }

    private var bar: some View {
        HStack(spacing: 0) {
            button(.home)
            button(.chart)
            Button { recording = model.selected } label: {
                Image(systemName: "plus").font(.system(size: 25, weight: .medium))
                    .foregroundStyle(.white).frame(width: 52, height: 52)
                    .background(LinearGradient(colors: [Color(red: 0.25, green: 0.62, blue: 1),
                                                        Color(red: 0.016, green: 0.404, blue: 0.96)],
                                               startPoint: .topLeading, endPoint: .bottomTrailing), in: Circle())
                    .overlay(Circle().strokeBorder(.white.opacity(0.35)))
                    .shadow(color: Theme.blue.opacity(0.2), radius: 6, y: 4)
            }
            .accessibilityLabel("记一笔")
            .disabled(model.selected?.isArchived != false)
            .opacity(model.selected?.isArchived == false ? 1 : 0.4)
            .padding(.horizontal, 7)
            button(.bill)
            button(.personal)
        }
        .buttonStyle(.plain)
        .padding(5)
        .modifier(GlassCapsule())
        .shadow(color: Color.black.opacity(0.12), radius: 11, y: 5)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("标签栏")
    }

    private func button(_ tab: MainTab) -> some View {
        let active = selected == tab
        return Button { selected = tab } label: {
            VStack(spacing: 3) {
                Image(systemName: tab.icon).font(.system(size: 21)).frame(height: 23)
                Text(tab.rawValue).font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.65)
            }
            .foregroundStyle(active ? Theme.blue : Theme.ink)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(active ? Theme.blue.opacity(0.14) : .clear, in: Capsule())
            .contentShape(Capsule())
        }
        .accessibilityLabel(tab.rawValue)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}
