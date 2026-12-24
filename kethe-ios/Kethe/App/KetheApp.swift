import SwiftUI

@main
struct KetheApp: App {
    @State private var model: AppModel

    init() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-KetheUITesting") {
            let api = API(baseURL: URL(string: "https://fixture.example.org")!, transport: RecordingFixture())
            _model = State(initialValue: AppModel(repository: Repository(api: api, store: FixtureStore())))
            return
        }
        #endif
        let address = Bundle.main.object(forInfoDictionaryKey: "APIBaseURL") as? String
        let url = address.flatMap { URL(string: $0) } ?? URL(fileURLWithPath: "/")
        let store = Keychain(service: "kethe.session." + url.absoluteString)
        _model = State(initialValue: AppModel(repository: Repository(api: API(baseURL: url), store: store)))
    }

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                switch model.screen {
                case .starting:
                    LoadingView()
                case .login:
                    LoginView(model: model)
                case .home:
                    HomeView(model: model)
                case .failed(let message):
                    RetryView(message: message) { Task { await model.restore() } }
                        .toolbar { Button("退出登录") { model.logout() } }
                case .removalFailed:
                    RetryView(message: "无法清除登录凭证，请解锁设备后重试。") { model.logout() }
                }
            }
            .id(model.screen == .home)
            .tint(Theme.action)
            .task {
                if model.screen == .starting { await model.restore() }
            }
        }
    }
}
