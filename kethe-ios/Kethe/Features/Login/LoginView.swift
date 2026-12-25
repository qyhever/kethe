import AuthenticationServices
import SwiftUI

struct LoginView: View {
    let model: AppModel
    @Environment(\.authorizationController) private var controller
    @State private var email = ""
    @State private var password = ""
    @State private var action: EmailAction?
    @State private var notice: String?

    private var address: String { email.trimmingCharacters(in: .whitespacesAndNewlines) }

    private enum Field { case email, password }
    @FocusState private var focus: Field?

    var body: some View {
        AuthScaffold { compact in
            form(compact: compact)
        }
        .toolbar(.hidden, for: .navigationBar)
        .disabled(model.signingIn)
        .navigationDestination(item: $action) { purpose in
            EmailForm(repository: model.repository, action: purpose, email: address) { address in
                email = address
                password = ""
                notice = purpose == .register ? "注册成功，请登录。" : "密码已重置，请使用新密码登录。"
                action = nil
            }
        }
    }

    private func form(compact: Bool) -> some View {
        VStack(spacing: 0) {
            VStack(spacing: compact ? 12 : 16) {
                AuthField(icon: "envelope", active: focus == .email, height: compact ? 54 : 58) {
                    TextField("请输入邮箱", text: $email)
                        .keyboardType(.emailAddress).textContentType(.username)
                        .focused($focus, equals: .email)
                        .submitLabel(.next).onSubmit { focus = .password }
                }
                AuthPasswordField(prompt: "请输入密码", text: $password, focus: $focus,
                                  field: .password, height: compact ? 54 : 58, current: true)
                    .submitLabel(.go).onSubmit(submit)
            }
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()

            Button("忘记密码？") { action = .reset }
                .font(.subheadline).foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .trailing)
                .padding(.bottom, 7)
            if let message = notice ?? model.loginMessage {
                Text(message).font(.callout).foregroundStyle(notice == nil ? Theme.muted : Theme.action)
                    .padding(.bottom, 12)
            }
            Button(model.signingIn ? "登录中…" : "登录", action: submit)
                .buttonStyle(AuthSubmitStyle(compact: compact))
                .disabled(address.isEmpty || password.isEmpty)

            if Passkeys.domain != nil {
                Button {
                    notice = nil
                    Task {
                        await model.signIn {
                            try await model.repository.passkeyLogin(controller)
                        }
                    }
                } label: {
                    Label("使用通行密钥登录", systemImage: "key")
                        .font(.body.weight(.semibold)).foregroundStyle(Theme.blue)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Theme.surface, in: Capsule())
                        .overlay(Capsule().strokeBorder(Theme.blue))
                }.padding(.top, 14)
            }
            HStack(spacing: 7) {
                Text("还没有账号？").foregroundStyle(Theme.muted)
                Button("立即注册") { action = .register }
                    .fontWeight(.semibold).foregroundStyle(Theme.blue)
            }.font(.subheadline).frame(minHeight: 44).padding(.top, 14)
        }
    }

    private func submit() {
        guard !address.isEmpty, !password.isEmpty else { return }
        notice = nil
        Task { await model.login(email: address, password: password) }
    }
}

struct AuthHeader: View {
    let title, subtitle: String

    var body: some View {
        VStack(spacing: 12) {
            BrandMark()
            Text(title).font(.title.bold())
            Text(subtitle).foregroundStyle(Theme.muted)
        }.padding(.vertical, 24)
    }
}
