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

    var body: some View {
        TabView(selection: $selected) {
            tab(.home) { HomeView(model: model) { selected = .chart } }
            tab(.chart) { report(yearly: false) }
            tab(.bill) { report(yearly: true) }
            tab(.personal) { PersonalView(model: model) { selected = .home } }
        }
        // Replace all ledger-scoped paths and drafts together, keeping the selected tab.
        .id(model.selected)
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
        NavigationStack { root() }
            .tabItem { Label(tab.rawValue, systemImage: tab.icon) }
            .tag(tab)
    }
}
