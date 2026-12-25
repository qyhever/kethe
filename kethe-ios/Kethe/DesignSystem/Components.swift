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

extension Theme {
    static func adaptive(_ light: Int, _ dark: Int) -> Color {
        Color(uiColor: UIColor { traits in
            let rgb = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                           blue: CGFloat(rgb & 255) / 255, alpha: 1)
        })
    }

    static let canvas = adaptive(0xf1f4f9, 0x090b10)
    static let surface = adaptive(0xffffff, 0x191d25)
    static let ink = adaptive(0x172338, 0xf5f7fc)
    static let muted = adaptive(0x697993, 0xa1aec2)
    static let blue = adaptive(0x086cea, 0x5aa8ff)
    static let line = adaptive(0xe9edf4, 0x303541)
}

struct GlassCapsule: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var opaque

    @ViewBuilder func body(content: Content) -> some View {
        if opaque {
            content.background(Theme.surface, in: Capsule())
                .overlay(Capsule().stroke(Theme.line))
        } else {
            #if compiler(>=6.2)
            if #available(iOS 26, *) {
                content.glassEffect(.regular, in: Capsule())
            } else {
                material(content)
            }
            #else
            material(content)
            #endif
        }
    }

    private func material(_ content: Content) -> some View {
        content.background(.regularMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.32)))
    }
}
