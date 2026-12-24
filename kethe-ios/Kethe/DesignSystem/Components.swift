import SwiftUI

enum Theme {
    static let action = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 41/255, green: 151/255, blue: 1, alpha: 1)
            : UIColor(red: 0, green: 0.4, blue: 0.8, alpha: 1)
    })
    static let heading = Font.largeTitle.weight(.semibold)
    static let amount = Font.title3.weight(.semibold).monospacedDigit()
}

struct AmountText: View {
    let value: Money

    var body: some View {
        Text(value.yuan, format: .currency(code: "CNY").precision(.fractionLength(2))
            .locale(Locale(identifier: "zh_CN")))
            .monospacedDigit()
            .privacySensitive()
    }
}

struct LoadingView: View {
    var body: some View {
        ProgressView("正在加载…").frame(maxWidth: .infinity, minHeight: 150)
    }
}

struct RetryView: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("暂时无法完成操作", systemImage: "exclamationmark.circle")
        } description: {
            Text(message)
        } actions: {
            Button("重试", action: retry).buttonStyle(.borderedProminent)
        }
    }
}

struct EmptyLedgerView: View {
    let reload: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("暂无可用账本", systemImage: "book.closed")
        } description: {
            Text("请在网页版创建或恢复账本。")
        } actions: {
            Button("刷新", action: reload)
        }
    }
}
