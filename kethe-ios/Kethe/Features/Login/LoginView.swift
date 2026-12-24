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
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Image(systemName: "book.closed.fill")
                    .font(.largeTitle)
                    .foregroundStyle(Theme.action)
                Text("登录 Kethe").font(Theme.heading)
                VStack(spacing: 16) {
                    TextField("邮箱", text: $email)
                        .keyboardType(.emailAddress)
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Divider()
                    SecureField("密码", text: $password)
                        .textContentType(.password)
                        .onSubmit(submit)
                }
                .padding()
                .background(Color(uiColor: .secondarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: 16))
                if let notice { Text(notice).foregroundStyle(Theme.action) }
                if let message = model.loginMessage, notice == nil {
                    Text(message).font(.callout).foregroundStyle(.red)
                }
                Button(action: submit) {
                    Text(model.signingIn ? "登录中…" : "登录")
                        .font(.headline).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .disabled(address.isEmpty || password.isEmpty)
                if Passkeys.domain != nil {
                    Button {
                        notice = nil
                        Task {
                            await model.signIn {
                                try await model.repository.passkeyLogin(controller)
                            }
                        }
                    } label: { Label("使用通行密钥登录", systemImage: "person.badge.key") }
                }
                HStack {
                    Button("注册账号") { action = .register }
                    Spacer()
                    Button("忘记密码") { action = .reset }
                }
            }
            .disabled(model.signingIn)
            .padding(24)
            .padding(.top, 48)
        }
        .sheet(item: $action) { purpose in
            NavigationStack {
                EmailForm(repository: model.repository, action: purpose, email: address) { address in
                    email = address
                    password = ""
                    notice = purpose == .register ? "注册成功，请登录。" : "密码已重置，请使用新密码登录。"
                    action = nil
                }
            }
        }
        .background(Color(uiColor: .systemGroupedBackground))
    }

    private func submit() {
        guard !address.isEmpty, !password.isEmpty else { return }
        notice = nil
        Task { await model.login(email: address, password: password) }
    }
}
