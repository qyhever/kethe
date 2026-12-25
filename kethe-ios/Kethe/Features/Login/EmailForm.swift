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
    private enum Field { case email, password, confirmation, code, username }
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @FocusState private var focus: Field?
    @State private var username = ""
    @State private var needsUsername = false
    @State private var code = ""
    @State private var password = ""
    @State private var confirmation = ""
    @State private var sending = false
    @State private var submitting = false
    @State private var resendAt: Date?
    @State private var notice: String?
    @State private var error: String?

    private var busy: Bool { sending || submitting }
    private var emailValid: Bool { email.trimmed.wholeMatch(of: /[^\s@]+@[^\s@]+\.[^\s@]+/) != nil }
    private var valid: Bool {
        emailValid && code.count == 6 && password.count >= 8 &&
        (action == .register ? (!needsUsername || !username.trimmed.isEmpty) : password == confirmation)
    }

    var body: some View {
        Group {
            if action == .register {
                AuthScaffold(registering: true) { compact in
                    registration(compact: compact)
                }
                .toolbar(.hidden, for: .navigationBar)
            } else if fixedEmail {
                settingsReset
            } else {
                forgotPassword
            }
        }
        .navigationBarBackButtonHidden(busy)
        .disabled(busy)
        .onChange(of: email) { _, _ in
            notice = nil
            error = nil
            code = ""
            needsUsername = false
            username = ""
        }
        .onChange(of: code) { _, value in
            code = String(value.filter { $0.isASCII && $0.isNumber }.prefix(6))
        }
        .task(id: resendAt) {
            guard let resendAt else { return }
            try? await Task.sleep(for: .seconds(max(0, resendAt.timeIntervalSinceNow)))
            if !Task.isCancelled { self.resendAt = nil }
        }
    }

    private func registration(compact: Bool) -> some View {
        let height: CGFloat = compact ? 54 : 58
        return VStack(spacing: 0) {
            VStack(spacing: compact ? 12 : 16) {
                emailField(height: height)
                if needsUsername {
                    AuthField(icon: "person", active: focus == .username, height: height) {
                        TextField("请设置其他用户名", text: $username).focused($focus, equals: .username)
                    }
                }
                VStack(alignment: .leading, spacing: 7) {
                    AuthPasswordField(prompt: "设置密码", text: $password, focus: $focus,
                                      field: .password, height: height)
                        .submitLabel(.next).onSubmit { focus = .code }
                    Text("密码需包含至少 8 位字符，建议包含字母、数字和符号")
                        .font(.footnote).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                }
                codeField(height: height)
                feedback
            }
            Button(submitting ? "注册中…" : "注册", action: submit)
                .buttonStyle(AuthSubmitStyle(compact: compact)).disabled(!valid)
                .padding(.top, 28)
            HStack(spacing: 7) {
                Text("已有账号？").foregroundStyle(Theme.muted)
                Button("去登录") { dismiss() }.fontWeight(.semibold).foregroundStyle(Theme.blue)
            }.font(.subheadline).frame(minHeight: 44).padding(.top, 14)
        }
    }

    private var forgotPassword: some View {
        GeometryReader { proxy in
            let compact = proxy.size.height < 700
            ScrollView {
                VStack(spacing: 0) {
                    Image("ResetHero").resizable().scaledToFit().frame(width: compact ? 128 : 160)
                        .shadow(color: Theme.blue.opacity(0.18), radius: 8, y: 8)
                        .accessibilityHidden(true)
                    Text("忘记密码").font(.system(size: compact ? 26 : 29, weight: .bold))
                        .padding(.top, compact ? 0 : 5)
                    Text("通过邮箱验证码重置你的账户密码")
                        .font(.subheadline).foregroundStyle(Theme.muted).padding(.top, 8)
                    resetCard.padding(.top, compact ? 14 : 18)
                    Button("返回登录") { dismiss() }
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.blue)
                        .frame(minHeight: 44).padding(.top, 15)
                }
                .padding(.horizontal, proxy.size.width <= 380 ? 12 : 15)
                .padding(.bottom, 30).frame(maxWidth: 430)
                .frame(maxWidth: .infinity)
            }.scrollDismissesKeyboard(.interactively)
        }
        .background {
            Image("ResetBackground").resizable().ignoresSafeArea()
                .opacity(scheme == .dark ? 0.08 : 1).accessibilityHidden(true)
        }
        .foregroundStyle(Theme.ink)
        .navigationTitle("忘记密码").navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
    }

    private var resetCard: some View {
        VStack(spacing: 16) {
            labeled("邮箱") { emailField(height: 44) }
            labeled("验证码") { codeField(height: 44) }
            labeled("新密码") {
                AuthPasswordField(prompt: "请输入新密码", text: $password, focus: $focus,
                                  field: .password, height: 44)
                    .submitLabel(.next).onSubmit { focus = .confirmation }
            }
            labeled("确认密码") {
                AuthPasswordField(prompt: "请再次输入新密码", text: $confirmation, focus: $focus,
                                  field: .confirmation, height: 44)
                    .submitLabel(.done).onSubmit(submit)
            }
            feedback
            Button(action: submit) {
                Text(submitting ? "重置中…" : "确认重置")
                    .font(.headline).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(Theme.blue, in: Capsule())
                    .shadow(color: Theme.blue.opacity(0.22), radius: 10, y: 6)
            }.disabled(!valid).opacity(valid && !busy ? 1 : 0.58)
        }
        .padding(.vertical, 20).padding(.horizontal, 16)
        .background(Theme.surface.opacity(0.91), in: RoundedRectangle(cornerRadius: 24))
        .shadow(color: Theme.blue.opacity(0.08), radius: 18, y: 10)
    }

    private func labeled<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(.subheadline.weight(.semibold))
            content()
        }
    }

    private func emailField(height: CGFloat) -> some View {
        AuthField(icon: "envelope", active: focus == .email, height: height) {
            TextField(action == .register ? "请输入邮箱" : "请输入邮箱地址", text: $email)
                .keyboardType(.emailAddress).textContentType(.emailAddress)
                .focused($focus, equals: .email).submitLabel(.next)
                .onSubmit { focus = action == .register ? .password : .code }
        }
    }

    private func codeField(height: CGFloat) -> some View {
        AuthField(icon: "checkmark.shield", active: focus == .code, height: height) {
            codeInput
            if action == .register {
                sendButton.font(.callout.weight(.medium))
                    .frame(minWidth: 108, minHeight: height)
                    .overlay(alignment: .leading) { Divider() }
            } else {
                sendButton.font(.footnote.weight(.semibold))
                    .frame(minWidth: 92, minHeight: 34)
                    .background(Theme.blue.opacity(0.08), in: Capsule()).padding(.trailing, 5)
            }
        }
    }

    private var codeInput: some View {
        TextField(fixedEmail ? "邮箱验证码" : "请输入验证码", text: $code)
            .keyboardType(.numberPad).textContentType(.oneTimeCode).focused($focus, equals: .code)
    }

    private var sendButton: some View {
        let enabled = emailValid && resendAt == nil && !busy
        return Button {
            Task { await perform(sendCode: true) }
        } label: {
            if let resendAt {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text("\(max(0, Int(ceil(resendAt.timeIntervalSince(context.date)))))s 后重发")
                }
            } else {
                Text(sending ? "发送中…" : fixedEmail ? "获取验证码" : "发送验证码")
            }
        }
        .foregroundStyle(enabled ? Theme.blue : Theme.muted)
        .disabled(!enabled)
    }

    @ViewBuilder private var feedback: some View {
        if let notice { Text(notice).font(.footnote).foregroundStyle(Theme.muted) }
        if action == .reset && !confirmation.isEmpty && confirmation != password {
            Text("两次密码不一致").font(.footnote).foregroundStyle(.red)
        } else if action == .reset && !password.isEmpty && password.count < 8 {
            Text("新密码至少需要 8 位字符").font(.footnote).foregroundStyle(Theme.muted)
        }
        if let error { Text(error).font(.footnote).foregroundStyle(.red) }
    }

    private func submit() {
        guard valid else { return }
        Task { await perform(sendCode: false) }
    }

    private var settingsReset: some View {
        SettingsPage {
            AuthHeader(title: "重置密码", subtitle: "通过邮箱验证码完成验证")
            VStack(spacing: 0) {
                LabeledContent("邮箱") {
                    Text(email).foregroundStyle(Theme.muted)
                }.settingsField()
                Divider()
                HStack {
                    codeInput
                    sendButton
                }.padding(.horizontal, 15).frame(minHeight: 51)
                Divider()
                LabeledContent("新密码") {
                    SecureField("请输入", text: $password).textContentType(.newPassword)
                }.settingsField()
                Divider()
                LabeledContent("确认密码") {
                    SecureField("请输入", text: $confirmation).textContentType(.newPassword)
                }.settingsField()
            }.reportCard()
            feedback
            Button(submitting ? "处理中…" : "重置密码", action: submit)
                .buttonStyle(EntryActionStyle(primary: true)).disabled(!valid)
        }
        .navigationTitle("重置密码")
    }

    private func perform(sendCode: Bool) async {
        guard !busy, sendCode ? (emailValid && resendAt == nil) : valid else { return }
        sending = sendCode
        submitting = !sendCode
        defer { sending = false; submitting = false }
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
                    let name = String(email.trimmed.prefix { $0 != "@" })
                    fields["username"] = needsUsername ? username.trimmed : name
                    fields["nickname"] = name
                    fields["password"] = password
                } else { fields["newPassword"] = password }
            }
            let _: EmptyResponse = try await repository.api.request("auth/" + path, body: JSONEncoder().encode(fields))
            if sendCode {
                resendAt = Date().addingTimeInterval(60)
                notice = action == .register ? "验证码已发送，请查收邮件。" : "若该邮箱已注册，请查收重置邮件。"
            } else { complete(email.trimmed) }
        } catch {
            if action == .register, error.localizedDescription == "用户名已存在" { needsUsername = true }
            self.error = error.localizedDescription
        }
    }
}
