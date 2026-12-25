import SwiftUI

struct SettingsTile: View {
    let icon: String
    var index = 1

    var body: some View {
        let colors = [0x00aa99, 0x2885ff, 0x16af73, 0x9a65eb, 0x3789ec, 0xed8c37]
        let rgb = colors[index % colors.count]
        let color = Theme.adaptive(rgb, rgb)
        Image(systemName: icon).font(.system(size: 19)).foregroundStyle(color)
            .frame(width: 38, height: 38)
            .background(color.opacity(0.11), in: RoundedRectangle(cornerRadius: 14))
            .accessibilityHidden(true)
    }
}

struct BrandMark: View {
    var person = false
    var size: CGFloat = 62

    var body: some View {
        Image(systemName: person ? "person" : "square.3.layers.3d")
            .font(.system(size: size * 0.57)).foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(LinearGradient(colors: [Color(red: 0.41, green: 0.77, blue: 1),
                                                Color(red: 0, green: 0.38, blue: 0.95)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: size * 0.3))
            .shadow(color: Theme.blue.opacity(0.15), radius: 7, y: 5)
            .accessibilityHidden(true)
    }
}

struct SettingsPage<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            VStack(spacing: 16, content: content)
                .padding(.horizontal, 16).padding(.vertical, 12)
        }.background(Theme.canvas).foregroundStyle(Theme.ink)
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
    }
}

struct SettingsLink<Destination: View>: View {
    let title: String
    let icon: String
    var index = 0
    var value = ""
    @ViewBuilder let destination: () -> Destination

    var body: some View {
        NavigationLink(destination: destination) {
            ReportRow(title: title, value: value) { SettingsTile(icon: icon, index: index) }
        }.buttonStyle(.plain).accessibilityLabel(title)
    }
}

extension View {
    func settingsField() -> some View {
        multilineTextAlignment(.trailing).padding(.horizontal, 15).frame(minHeight: 51)
    }

    func settingsForm() -> some View {
        scrollContentBackground(.hidden).background(Theme.canvas)
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
    }

    func primaryFormAction() -> some View {
        buttonStyle(EntryActionStyle(primary: true))
            .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
    }
}
