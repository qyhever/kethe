import SwiftUI

struct LoginView: View {
    let model: AppModel
    @State private var email = ""
    @State private var password = ""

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
                if let message = model.loginMessage {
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
            }
            .disabled(model.signingIn)
            .padding(24)
            .padding(.top, 48)
        }
        .background(Color(uiColor: .systemGroupedBackground))
    }

    private func submit() {
        guard !address.isEmpty, !password.isEmpty else { return }
        Task { await model.login(email: address, password: password) }
    }
}
