import SwiftUI

struct AuthScaffold<Content: View>: View {
    var registering = false
    @ViewBuilder let content: (Bool) -> Content
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { proxy in
            let height = proxy.size.height + proxy.safeAreaInsets.top + proxy.safeAreaInsets.bottom
            let compact = height <= 760
            let top = registering ? (compact ? 42 : min(98, height * 0.10)) : (compact ? 74 : min(128, height * 0.135))
            let gap = registering ? (compact ? 22 : min(40, height * 0.04)) : (compact ? 38 : min(72, height * 0.076))
            ScrollView {
                VStack(spacing: 0) {
                    brand
                        .padding(.top, max(0, top - proxy.safeAreaInsets.top))
                    content(compact)
                        .padding(.horizontal, proxy.size.width <= 380 ? 18 : 24)
                        .frame(maxWidth: 430)
                        .padding(.top, gap)
                    Spacer(minLength: 28)
                    HStack(spacing: 15) {
                        Rectangle().fill(Theme.line).frame(width: 44, height: 1)
                        Text("记录每一份收支   让生活更清晰")
                            .font(.footnote).tracking(0.3).multilineTextAlignment(.center)
                        Rectangle().fill(Theme.line).frame(width: 44, height: 1)
                    }
                    .foregroundStyle(Theme.muted)
                    .padding(.bottom, 64)
                }
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
                .background(alignment: .bottom) {
                    Image("LoginLandscape").resizable()
                        .frame(height: min(250, max(200, height * 0.258)))
                        .offset(y: proxy.safeAreaInsets.bottom)
                        .opacity(scheme == .dark ? 0.14 : 1)
                        .accessibilityHidden(true)
                }
            }
            .scrollClipDisabled()
            .scrollDismissesKeyboard(.interactively)
        }
        .background {
            ZStack {
                Color(uiColor: .systemBackground)
                RadialGradient(colors: [Theme.blue.opacity(0.07), .clear],
                               center: UnitPoint(x: 0.91, y: 0.08), startRadius: 0, endRadius: 288)
                RadialGradient(colors: [Theme.blue.opacity(0.04), .clear],
                               center: UnitPoint(x: 0.05, y: 0.46), startRadius: 0, endRadius: 240)
            }.ignoresSafeArea()
        }
        .foregroundStyle(Theme.ink)
    }

    private var brand: some View {
        VStack(spacing: 4) {
            Image("LoginLeaves").accessibilityHidden(true)
                .overlay(alignment: .bottom) {
                    Text("刻合").font(.system(size: 30, weight: .bold)).padding(.bottom, 12)
                }
            Text("认真生活，从一笔开始")
                .font(.callout).tracking(0.7).foregroundStyle(Theme.muted).frame(minHeight: 24)
        }
    }
}

struct AuthField<Content: View>: View {
    let icon: String
    let active: Bool
    let height: CGFloat
    @ViewBuilder let content: () -> Content

    var body: some View {
        let small = height == 44
        let shape = RoundedRectangle(cornerRadius: small ? 11 : 14)
        HStack(spacing: small ? 10 : 14) {
            Image(systemName: icon)
                .font(.system(size: small ? 18 : 20)).frame(width: 22)
                .foregroundStyle(active ? Theme.blue : Theme.muted).accessibilityHidden(true)
            content()
        }
        .font(small ? .subheadline : .body)
        .padding(.leading, small ? 14 : 21)
        .padding(.trailing, icon == "envelope" ? 16 : 0)
        .frame(minHeight: height)
        .background(small ? Theme.adaptive(0xf8fbff, 0x222936) : Theme.surface, in: shape)
        .overlay(shape.strokeBorder(active ? Theme.blue.opacity(0.5) : Theme.line))
        .shadow(color: active ? Theme.blue.opacity(0.12) : .black.opacity(0.04), radius: 4, y: 2)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
    }
}

struct AuthPasswordField<Field: Hashable>: View {
    let prompt: String
    @Binding var text: String
    let focus: FocusState<Field?>.Binding
    let field: Field
    let height: CGFloat
    var current = false
    @State private var visible = false

    var body: some View {
        AuthField(icon: "lock", active: focus.wrappedValue == field, height: height) {
            Group {
                if visible {
                    TextField(prompt, text: $text)
                } else {
                    SecureField(prompt, text: $text)
                }
            }
            .textContentType(current ? .password : .newPassword).privacySensitive()
            .focused(focus, equals: field)
            Button {
                visible.toggle()
                focus.wrappedValue = field
            } label: {
                Image(systemName: visible ? "eye" : "eye.slash")
                    .frame(width: height == 44 ? 44 : 54, height: 44).foregroundStyle(Theme.muted)
            }.accessibilityLabel(visible ? "隐藏密码" : "显示密码")
        }
    }
}

struct AuthSubmitStyle: ButtonStyle {
    let compact: Bool
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.title3.weight(.semibold)).tracking(1).foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: compact ? 58 : 66)
            .background(LinearGradient(colors: [Color(red: 0.29, green: 0.57, blue: 0.97), Theme.blue, Theme.action],
                                       startPoint: .topLeading, endPoint: .bottomTrailing), in: Capsule())
            .shadow(color: Theme.blue.opacity(0.22), radius: 10, y: 6)
            .opacity(enabled ? (configuration.isPressed ? 0.8 : 1) : 0.58)
    }
}
