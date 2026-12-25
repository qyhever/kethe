import AuthenticationServices
import SwiftUI

struct PasskeyView: View {
    let repository: Repository
    @Environment(\.authorizationController) private var controller
    @State private var keys: PasskeyList?
    @State private var password = ""
    @State private var busy = false
    @State private var error: String?
    @State private var removing: PasskeyList.Key?

    var body: some View {
        Form {
            if let keys {
                Section("已绑定") {
                    if keys.items.isEmpty { Text("暂无通行密钥") }
                    ForEach(keys.items) { item in
                        HStack {
                            SettingsTile(icon: "key")
                            Text(item.name)
                            Spacer()
                            Button("移除", role: .destructive) { removing = item }
                                .disabled(keys.requiresPassword && password.isEmpty)
                        }
                    }
                }
                if keys.requiresPassword {
                    SecureField("输入当前密码以添加或移除", text: $password).textContentType(.password)
                }
                if keys.available {
                    Button("添加通行密钥") { Task { await update(add: true) } }
                        .primaryFormAction()
                        .disabled(keys.requiresPassword && password.isEmpty)
                } else {
                    Text("服务端未启用通行密钥或关联域名不匹配。")
                }
            }
            if busy { ProgressView() }
            if let error {
                RetryView(message: error) { Task { await update() } }
            }
        }
        .settingsForm().navigationTitle("通行密钥")
        .disabled(busy)
        .navigationBarBackButtonHidden(busy)
        .confirmationDialog("移除后将无法再用此密钥登录", isPresented: Binding(
            get: { removing != nil }, set: { if !$0 { removing = nil } }
        ), titleVisibility: .visible, presenting: removing) { key in
            Button("移除 \(key.name)", role: .destructive) { Task { await update(remove: key.id) } }
        }
        .task { await update() }
    }

    private func update(add: Bool = false, remove: String? = nil) async {
        guard !busy else { return }
        busy = true
        error = nil
        defer { busy = false; password = "" }
        do {
            if add { try await repository.registerKey(controller, password: password) }
            if let remove {
                let body = try JSONEncoder().encode(password.isEmpty ? [:] : ["password": password])
                let _: EmptyResponse = try await repository.authorized("auth/passkeys/\(remove)", body: body, method: "DELETE")
            }
            keys = try await repository.authorized("auth/passkeys")
        } catch is CancellationError {
            return
        } catch {
            self.error = error.localizedDescription
            if case APIError.server(403, _) = error {
                keys = try? await repository.authorized("auth/passkeys")
            }
        }
    }
}
