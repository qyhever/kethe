import PhotosUI
import SwiftUI

struct PersonalView: View {
    let model: AppModel
    let openHome: () -> Void
    @State private var user: CurrentUser?
    @State private var error: String?
    @State private var confirming = false

    var body: some View {
        SettingsPage {
            ReportHeader(title: "我的") {
                NavigationLink { settings } label: {
                    Image(systemName: "gearshape").font(.title3)
                        .frame(width: 44, height: 44).modifier(GlassCapsule())
                }.accessibilityLabel("设置")
            }.buttonStyle(.plain)
            if let user {
                NavigationLink {
                    ProfileView(model: model, user: $user)
                } label: {
                    HStack(spacing: 12) {
                        Avatar(model: model, path: user.avatar, size: 46)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(user.nickname ?? user.username ?? "个人资料").bold()
                            Text(user.email ?? "").font(.footnote).foregroundStyle(Theme.muted)
                        }.privacySensitive()
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(Theme.muted)
                    }.padding(14).contentShape(Rectangle())
                }.buttonStyle(.plain).reportCard().accessibilityIdentifier("personal.profile")
            } else if let error {
                RetryView(message: error) { Task { await load() } }
            } else { LoadingView() }
            VStack(spacing: 0) {
                SettingsLink(title: "账本管理", icon: "book") {
                    LedgerManager(model: model, openHome: openHome)
                }
                if let ledger = model.selected {
                    ForEach([DirectoryKind.category, .account, .member, .project, .merchant], id: \.self) { kind in
                        Divider()
                        SettingsLink(title: kind.label + "设置", icon: kind.symbol, index: kind.tintIndex) {
                            DirectoryView(model: model, ledger: ledger, kind: kind)
                        }
                    }
                } else {
                    EmptyLedgerView { Task { await model.reload() } }
                }
            }.reportCard()
            VStack(spacing: 0) {
                SettingsLink(title: "数据导出", icon: "arrow.down.to.line") {
                    if let ledger = model.selected {
                        DataExportView(model: model, ledger: ledger)
                    } else { Text("暂无可导出的账本") }
                }
                Divider()
                placeholder("主题设置", "paintpalette", 1)
                Divider()
                placeholder("货币设置", "globe", 2)
            }.reportCard()
            VStack(spacing: 0) {
                SettingsLink(title: "关于产品", icon: "info.circle") {
                    SettingsPage {
                        AuthHeader(title: "Kethe", subtitle: "iOS · " +
                            (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""))
                        feedback.reportCard()
                    }.navigationTitle("关于产品")
                }
                Divider()
                feedback
            }.reportCard()
            Button(role: .destructive) { confirming = true } label: {
                Text("退出登录").font(.headline).foregroundStyle(.red)
                    .frame(maxWidth: .infinity, minHeight: 48).background(Theme.surface, in: Capsule())
            }.accessibilityIdentifier("personal.logout")
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { if user == nil { await load() } }
        .confirmationDialog("退出当前账号？", isPresented: $confirming, titleVisibility: .visible) {
            Button("退出登录", role: .destructive) { model.logout() }
            Button("取消", role: .cancel) {}
        }
    }

    private var feedback: some View {
        SettingsLink(title: "意见反馈", icon: "message", index: 1) {
            FeedbackView(repository: model.repository)
        }
    }

    private func placeholder(_ title: String, _ icon: String, _ index: Int) -> some View {
        SettingsLink(title: title, icon: icon, index: index) {
            SettingsPage {
                SettingsTile(icon: icon, index: index).padding(.top, 28)
                Text("功能开发中").foregroundStyle(Theme.muted)
            }.navigationTitle(title)
        }
    }

    private var settings: some View {
        SettingsPage {
            VStack(spacing: 0) {
                SettingsLink(title: "账号与安全", icon: "checkmark.shield") {
                    security
                }
                Divider()
                SettingsLink(title: "隐私与提醒", icon: "hand.raised", index: 1) {
                    SystemSettings(model: model)
                }
            }.reportCard()
        }.navigationTitle("设置")
    }

    private var security: some View {
        SettingsPage {
            VStack(spacing: 0) {
                if Passkeys.domain != nil {
                    SettingsLink(title: "通行密钥", icon: "key") {
                        PasskeyView(repository: model.repository)
                    }
                    Divider()
                }
                if let email = user?.email, !email.isEmpty {
                    SettingsLink(title: "重置密码", icon: "lock", index: 1) {
                        let session = model.repository.session
                        EmailForm(repository: model.repository, action: .reset, email: email,
                                  complete: { _ in
                                      if model.repository.session == session {
                                          model.logout(message: "密码已重置，请使用新密码登录。")
                                      }
                                  }, fixedEmail: true)
                    }
                } else if let error {
                    RetryView(message: error) { Task { await load() } }
                } else {
                    Text("暂无可用于重置密码的邮箱").padding()
                }
                Divider()
                SettingsLink(title: "登录设备", icon: "iphone", index: 2) {
                    DevicesView(repository: model.repository)
                }
            }.reportCard()
        }.navigationTitle("账号与安全")
    }

    private func load() async {
        error = nil
        do { user = try await model.repository.user() }
        catch { self.error = error.localizedDescription }
    }
}

private struct Avatar: View {
    let model: AppModel
    let path: String?
    let size: CGFloat

    @State private var loaded: (url: URL, image: UIImage)?

    var body: some View {
        let api = model.repository.api
        let url = api.avatarURL(path)
        Group {
            if let loaded, loaded.url == url {
                Image(uiImage: loaded.image).renderingMode(.original).resizable().scaledToFill()
            } else {
                BrandMark(person: true, size: size)
            }
        }
        .frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: size * 0.3))
        .task(id: url) {
            guard loaded?.url != url else { return }
            loaded = nil
            guard let url,
                  let (data, status) = try? await api.transport.send(URLRequest(url: url)),
                  !Task.isCancelled, (200..<300).contains(status),
                  let image = UIImage(data: data) else { return }
            loaded = (url, image)
        }
    }
}

private struct ProfileView: View {
    let model: AppModel
    @Binding var user: CurrentUser?

    var body: some View {
        Form {
            if let current = user {
                NavigationLink {
                    ProfileEditor(model: model, user: $user, field: .avatar)
                } label: {
                    LabeledContent("头像") { Avatar(model: model, path: current.avatar, size: 38) }
                }
                NavigationLink {
                    ProfileEditor(model: model, user: $user, field: .nickname)
                } label: { LabeledContent("昵称", value: current.nickname ?? "") }
                NavigationLink {
                    ProfileEditor(model: model, user: $user, field: .username)
                } label: { LabeledContent("用户名", value: current.username ?? "") }
                if current.isSystemDefault == true { Text("系统默认用户不可修改资料。") }
            }
        }.disabled(user?.isSystemDefault == true).settingsForm().navigationTitle("个人资料")
    }
}

private struct ProfileEditor: View {
    enum Field: String { case nickname = "昵称", username = "用户名", avatar = "头像" }
    let model: AppModel
    @Binding var user: CurrentUser?
    let field: Field
    @Environment(\.dismiss) private var dismiss
    @State private var value = ""
    @State private var avatar: PhotosPickerItem?
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        SettingsPage {
            if field == .avatar {
                Avatar(model: model, path: user?.avatar, size: 72).padding(.top, 28)
                Text("支持 JPG、PNG、WebP").foregroundStyle(Theme.muted)
                PhotosPicker("更换头像", selection: $avatar, matching: .images)
                    .buttonStyle(EntryActionStyle(primary: true))
                    .onChange(of: avatar) { _, item in
                        if let item { Task { await save(item) } }
                    }
            } else {
                LabeledContent(field.rawValue) {
                    TextField("请输入", text: $value).textInputAutocapitalization(.never).autocorrectionDisabled()
                }.settingsField().reportCard()
                Button("保存") { Task { await save(nil) } }
                    .buttonStyle(EntryActionStyle(primary: true))
                    .disabled(!(1...50).contains(value.trimmed.unicodeScalars.count))
            }
            if busy { ProgressView() }
            if let error { Text(error).foregroundStyle(.red) }
        }.navigationTitle("设置" + field.rawValue)
            .onAppear { value = (field == .username ? user?.username : user?.nickname) ?? "" }
            .disabled(busy).navigationBarBackButtonHidden(busy)
    }

    private func save(_ item: PhotosPickerItem?) async {
        guard !busy, let current = user, current.isSystemDefault != true else { return }
        let session = model.repository.session
        busy = true
        error = nil
        defer { busy = false; avatar = nil }
        do {
            if let item {
                guard let data = try await item.loadTransferable(type: Data.self),
                      let image = UIImage(data: data),
                      let thumbnail = image.preparingThumbnail(of: CGSize(width: 1024, height: 1024)),
                      let jpeg = thumbnail.jpegData(compressionQuality: 0.85) else {
                    throw APIError.server(400, "无法读取这张照片。")
                }
                guard model.repository.session == session else { return }
                user = try await model.repository.uploadAvatar(jpeg)
            } else {
                user = try await model.repository.updateProfile(
                    field == .username ? .username : .nickname, value: value.trimmed)
            }
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}

private struct DevicesView: View {
    let repository: Repository
    @State private var sessions: LoginSessions?
    @State private var revoking: LoginSessions.Device?
    @State private var error: String?
    @State private var busy = false

    var body: some View {
        List {
            if busy { ProgressView() }
            if let error { RetryView(message: error) { Task { await load() } } }
            if let sessions {
                if sessions.sessions.isEmpty { Text("暂无登录设备") }
                ForEach(sessions.sessions) { device in
                    HStack {
                        SettingsTile(icon: "iphone")
                        VStack(alignment: .leading, spacing: 4) {
                            Text(device.deviceLabel).font(.headline)
                            if let last = LedgerTime.parse(device.lastActiveAt) {
                                Text("最近活跃 " + last.formatted()).font(.caption)
                            }
                        }
                        Spacer()
                        if device.id == sessions.currentSessionId {
                            Label("当前设备", systemImage: "checkmark")
                        } else {
                            Button("退出", role: .destructive) { revoking = device }
                        }
                    }
                }
            }
        }
        .settingsForm().navigationTitle("登录设备")
        .disabled(busy)
        .task { await load() }
        .refreshable { await load() }
        .confirmationDialog("退出该设备后需要重新登录。",
                            isPresented: Binding(get: { revoking != nil }, set: { if !$0 { revoking = nil } }),
                            titleVisibility: .visible, presenting: revoking) { device in
            Button("退出 \(device.deviceLabel)", role: .destructive) { Task { await load(revoke: device) } }
        }
    }

    private func load(revoke: LoginSessions.Device? = nil) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            if let revoke, revoke.id != sessions?.currentSessionId {
                try await repository.revoke(revoke)
                sessions = nil
            }
            sessions = try await repository.authorized("auth/sessions") as LoginSessions
            error = nil
        } catch { self.error = error.localizedDescription }
    }
}

private struct FeedbackView: View {
    let repository: Repository
    @State private var content = ""
    @State private var busy = false
    @State private var sent = false
    @State private var error: String?

    var body: some View {
        SettingsPage {
            TextField("描述你的问题或建议", text: $content, axis: .vertical).lineLimit(7...12).padding().reportCard()
            Text("\(content.trimmed.unicodeScalars.count) / 1000").font(.caption)
            if let error { Text(error).foregroundStyle(.red) }
            if sent { Label("反馈已提交", systemImage: "checkmark.circle") }
            Button(busy ? "提交中…" : "提交反馈") {
                Task {
                    guard !busy else { return }
                    busy = true
                    defer { busy = false }
                    do {
                        try await repository.feedback(content.trimmed)
                        content = ""
                        sent = true
                        error = nil
                    } catch { self.error = error.localizedDescription }
                }
            }
            .buttonStyle(EntryActionStyle(primary: true))
            .disabled(!(1...1000).contains(content.trimmed.unicodeScalars.count))
        }
        .onChange(of: content) { _, value in if !value.isEmpty { sent = false } }
        .disabled(busy)
        .navigationTitle("意见反馈")
    }
}
