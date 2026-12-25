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
    var fixedEmail = false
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
        let title = action == .register ? "注册" : fixedEmail ? "重置密码" : "忘记密码"
        SettingsPage {
            AuthHeader(title: title, subtitle: "通过邮箱验证码完成验证")
            VStack(spacing: 0) {
                if action == .register {
                    LabeledContent("用户名") {
                        TextField("请输入", text: $username).textInputAutocapitalization(.never).autocorrectionDisabled()
                    }.settingsField()
                    Divider()
                    LabeledContent("昵称") { TextField("请输入", text: $nickname) }.settingsField()
                    Divider()
                }
                LabeledContent("邮箱") {
                    TextField("请输入", text: $email).keyboardType(.emailAddress)
                        .textContentType(.emailAddress).textInputAutocapitalization(.never)
                        .autocorrectionDisabled().disabled(fixedEmail)
                        .onChange(of: email) { _, _ in notice = nil; code = "" }
                }.settingsField()
                Divider()
                HStack {
                    TextField("邮箱验证码", text: $code).keyboardType(.numberPad).textContentType(.oneTimeCode)
                    Button("获取验证码") { Task { await perform(sendCode: true) } }
                        .foregroundStyle(Theme.blue).disabled(email.trimmed.isEmpty)
                }.padding(.horizontal, 15).frame(minHeight: 51)
                Divider()
                LabeledContent(action == .reset ? "新密码" : "密码") {
                    SecureField("请输入", text: $password).textContentType(.newPassword)
                }.settingsField()
                Divider()
                LabeledContent("确认密码") {
                    SecureField("请输入", text: $confirmation).textContentType(.newPassword)
                }.settingsField()
            }.reportCard()
            if let notice { Text(notice).font(.footnote) }
            if !confirmation.isEmpty && confirmation != password {
                Text("两次密码不一致").foregroundStyle(.red)
            }
            if let error { Text(error).foregroundStyle(.red) }
            Button(busy ? "处理中…" : action == .register ? "注册" : "重置密码") {
                Task { await perform(sendCode: false) }
            }.buttonStyle(EntryActionStyle(primary: true)).disabled(!valid)
        }
        .navigationTitle(title)
        .navigationBarBackButtonHidden(busy)
        .disabled(busy)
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
