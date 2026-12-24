import SwiftUI

enum EmailAction: String, Identifiable {
    case register = "注册账号", reset = "重置密码"
    var id: String { rawValue }
}

struct EmailForm: View {
    let repository: Repository
    let action: EmailAction
    @State var email: String
    let complete: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var username = ""
    @State private var nickname = ""
    @State private var code = ""
    @State private var password = ""
    @State private var confirmation = ""
    @State private var busy = false
    @State private var notice: String?
    @State private var error: String?

    private var valid: Bool {
        !email.trimmed.isEmpty && code.wholeMatch(of: /[0-9]{6}/) != nil &&
        !password.isEmpty && password == confirmation &&
        (action == .reset || (!username.trimmed.isEmpty && !nickname.trimmed.isEmpty))
    }

    var body: some View {
        Form {
            Section("验证邮箱") {
                TextField("邮箱", text: $email).keyboardType(.emailAddress)
                    .textContentType(.emailAddress).textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onChange(of: email) { _, _ in notice = nil; code = "" }
                Button("发送验证码") { Task { await perform(sendCode: true) } }
                    .disabled(email.trimmed.isEmpty)
                if let notice { Text(notice).font(.footnote) }
                TextField("6 位验证码", text: $code).keyboardType(.numberPad).textContentType(.oneTimeCode)
            }
            Section {
                if action == .register {
                    TextField("用户名", text: $username).textInputAutocapitalization(.never)
                    TextField("昵称", text: $nickname)
                }
                SecureField("新密码", text: $password).textContentType(.newPassword)
                SecureField("确认密码", text: $confirmation).textContentType(.newPassword)
                if !confirmation.isEmpty && confirmation != password {
                    Text("两次密码不一致").foregroundStyle(.red)
                }
            }
            if let error { Text(error).foregroundStyle(.red) }
            if busy { ProgressView() }
            Button(action.rawValue) { Task { await perform(sendCode: false) } }.disabled(!valid)
        }
        .navigationTitle(action.rawValue)
        .toolbar { Button("取消") { dismiss() }.disabled(busy) }
        .disabled(busy)
        .interactiveDismissDisabled(busy)
    }

    private func perform(sendCode: Bool) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        error = nil
        notice = nil
        do {
            var fields = ["email": email.trimmed]
            let path: String
            if sendCode {
                path = action == .register ? "registration-code" : "password-reset-code"
            } else {
                path = action == .register ? "register" : "reset-password"
                fields["verificationCode"] = code
                if action == .register {
                    fields["username"] = username.trimmed
                    fields["nickname"] = nickname.trimmed
                    fields["password"] = password
                } else { fields["newPassword"] = password }
            }
            let _: EmptyResponse = try await repository.api.request("auth/" + path, body: JSONEncoder().encode(fields))
            if sendCode {
                notice = action == .register ? "验证码已发送，请查收邮件。" : "若该邮箱已注册，请查收重置邮件。"
            } else { complete(email.trimmed) }
        } catch { self.error = error.localizedDescription }
    }
}
