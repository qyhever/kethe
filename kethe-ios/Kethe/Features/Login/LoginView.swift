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

    var body: some View {
        SettingsPage {
            AuthHeader(title: "Kethe", subtitle: "登录你的账本")
            VStack(spacing: 0) {
                LabeledContent("邮箱") {
                    TextField("请输入", text: $email).keyboardType(.emailAddress)
                        .textContentType(.username).textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }.settingsField()
                Divider()
                LabeledContent("密码") {
                    SecureField("请输入", text: $password).textContentType(.password).onSubmit(submit)
                }.settingsField()
            }.reportCard()
            if let notice { Text(notice).foregroundStyle(Theme.action) }
            if let message = model.loginMessage, notice == nil {
                Text(message).font(.callout).foregroundStyle(Theme.muted)
            }
            Button(model.signingIn ? "登录中…" : "登录", action: submit)
                .buttonStyle(EntryActionStyle(primary: true))
                .disabled(address.isEmpty || password.isEmpty)
            HStack {
                Button("注册账号") { action = .register }
                Spacer()
                Button("忘记密码？") { action = .reset }
            }.foregroundStyle(Theme.blue).frame(minHeight: 44)
            if Passkeys.domain != nil {
                Button {
                    notice = nil
                    Task {
                        await model.signIn {
                            try await model.repository.passkeyLogin(controller)
                        }
                    }
                } label: { Label("使用通行密钥登录", systemImage: "faceid") }
                .buttonStyle(EntryActionStyle(primary: false))
            }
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
