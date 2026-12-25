import PhotosUI
import SwiftUI

struct PersonalView: View {
    let model: AppModel
    @State private var user: CurrentUser?
    @State private var username = ""
    @State private var nickname = ""
    @State private var avatar: PhotosPickerItem?
    @State private var busy = false
    @State private var message: String?
    @State private var error: String?

    var body: some View {
        Form {
            NavigationLink("账本与资料管理") { ManagementView(model: model) }
            if let user {
                Section("个人资料") {
                    LabeledContent("邮箱", value: user.email ?? "")
                    HStack {
                        AsyncImage(url: avatarURL(user.avatar)) { image in
                            image.resizable().scaledToFill()
                        } placeholder: { Image(systemName: "person.crop.circle").font(.largeTitle) }
                        .frame(width: 64, height: 64).clipShape(Circle())
                        PhotosPicker("更换头像", selection: $avatar, matching: .images)
                    }
                    TextField("用户名", text: $username).textInputAutocapitalization(.never)
                    TextField("昵称", text: $nickname)
                    if user.isSystemDefault == true {
                        Text("系统默认用户不可修改资料。")
                    } else {
                        Button("保存资料") { Task { await update(.save) } }
                            .disabled(!(1...50).contains(username.trimmed.count)
                                      || !(1...50).contains(nickname.trimmed.count))
                    }
                }
                .disabled(user.isSystemDefault == true)
            }
            if busy { ProgressView() }
            if let error {
                Text(error).foregroundStyle(.red)
                if user == nil { Button("重试") { Task { await update(.load) } } }
            }
            if let message { Text(message).foregroundStyle(Theme.action) }
            Section {
                if Passkeys.domain != nil {
                    NavigationLink("通行密钥") { PasskeyView(repository: model.repository) }
                }
                NavigationLink("隐私与提醒") { SystemSettings(model: model) }
                NavigationLink("登录设备") { DevicesView(repository: model.repository) }
                NavigationLink("意见反馈") { FeedbackView(repository: model.repository) }
                Button("退出登录", role: .destructive) { model.logout() }
            }
        }
        .navigationTitle("我的")
        .disabled(busy)
        .task { if user == nil { await update(.load) } }
        .onChange(of: avatar) { _, item in
            if let item { Task { await update(.upload(item)) } }
        }
    }

    private func avatarURL(_ string: String?) -> URL? {
        guard let string, let url = URL(string: string, relativeTo: model.repository.api.baseURL),
              url.scheme == "https" else { return nil }
        return url.absoluteURL
    }

    private enum Action { case load, save, upload(PhotosPickerItem) }

    private func update(_ action: Action) async {
        guard !busy else { return }
        busy = true
        error = nil
        message = nil
        defer { busy = false }
        do {
            switch action {
            case .load:
                user = try await model.repository.user()
            case .save:
                user = try await model.repository.updateProfile(username: username.trimmed, nickname: nickname.trimmed)
                message = "资料已保存"
            case .upload(let item):
                defer { avatar = nil }
                guard let data = try await item.loadTransferable(type: Data.self),
                      let image = UIImage(data: data),
                      let thumbnail = image.preparingThumbnail(of: CGSize(width: 1024, height: 1024)),
                      let jpeg = thumbnail.jpegData(compressionQuality: 0.85) else {
                    throw APIError.server(400, "无法读取这张照片。")
                }
                user = try await model.repository.uploadAvatar(jpeg)
                message = "头像已更新"
                return
            }
            username = user?.username ?? ""
            nickname = user?.nickname ?? ""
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
                ForEach(sessions.sessions) { device in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(device.deviceLabel).font(.headline)
                        if let last = LedgerTime.parse(device.lastActiveAt) {
                            Text("最近活跃 " + last.formatted()).font(.caption)
                        }
                        if device.id == sessions.currentSessionId {
                            Label("当前设备", systemImage: "checkmark")
                        } else {
                            Button("退出该设备", role: .destructive) { revoking = device }
                        }
                    }
                }
            }
        }
        .navigationTitle("登录设备")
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
        Form {
            TextField("请描述遇到的问题或建议", text: $content, axis: .vertical).lineLimit(5...12)
            Text("\(content.trimmed.count) / 1000").font(.caption)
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
            .disabled(!(1...1000).contains(content.trimmed.count))
        }
        .onChange(of: content) { _, value in if !value.isEmpty { sent = false } }
        .disabled(busy)
        .navigationTitle("意见反馈")
    }
}
