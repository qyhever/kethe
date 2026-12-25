import SwiftUI

@main
struct KetheApp: App {
    @Environment(\.scenePhase) private var phase
    @State private var quick = false
    @State private var model: AppModel

    init() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-KetheUITesting") {
            if ProcessInfo.processInfo.arguments.contains("-QuickEntry") {
                QuickEntryRequest.shared.pending = true
            }
            let api = API(baseURL: URL(string: "https://fixture.example.org")!, transport: RecordingFixture())
            let repo = Repository(api: api, store: FixtureStore(), offline: OfflineStore(memoryOnly: true))
            _model = State(initialValue: AppModel(repository: repo))
            return
        }
        #endif
        let address = Bundle.main.object(forInfoDictionaryKey: "APIBaseURL") as? String
        let url = address.flatMap { URL(string: $0) } ?? URL(fileURLWithPath: "/")
        let store = Keychain(service: "kethe.session." + url.absoluteString)
        _model = State(initialValue: AppModel(repository: Repository(api: API(baseURL: url), store: store)))
    }

    #if DEBUG
    private var testAppearance: ColorScheme? {
        let args = ProcessInfo.processInfo.arguments
        guard args.contains("-KetheUITesting"), args.contains("-HomeSample") else { return nil }
        return args.contains("-Dark") ? .dark : .light
    }
    #endif

    var body: some Scene {
        WindowGroup {
            Group {
                switch model.screen {
                case .starting:
                    LoadingView()
                case .login:
                    NavigationStack { LoginView(model: model) }
                case .home:
                    MainTabs(model: model)
                case .failed(let message):
                    NavigationStack {
                        RetryView(message: message) { Task { await model.restore() } }
                            .toolbar { Button("退出登录") { model.logout() } }
                    }
                case .removalFailed:
                    RetryView(message: "无法清除登录凭证，请解锁设备后重试。") { model.logout() }
                }
            }
            .id(model.screen == .home)
            #if DEBUG
            .preferredColorScheme(testAppearance)
            #endif
            .tint(Theme.action)
            .accessibilityHidden(model.privacy.locked || !model.privacy.active)
            .allowsHitTesting(!model.privacy.locked && model.privacy.active)
            .onChange(of: phase, initial: true) { _, value in model.privacy.update(value) }
            .onOpenURL { url in
                if url.absoluteString == WidgetSummary.recordURL.absoluteString { QuickEntryRequest.shared.pending = true }
            }
            .onChange(of: model.screen) { _, screen in
                if screen != .home { quick = false }
            }
            .onChange(of: QuickEntryRequest.shared.pending && model.privacy.active &&
                      !model.privacy.locked && model.screen != .starting, initial: true) { _, ready in
                guard ready else { return }
                QuickEntryRequest.shared.pending = false
                quick = model.screen == .home
            }
            .sheet(isPresented: $quick) {
                if model.screen == .home { QuickEntryView(model: model) }
            }
            .task(id: model.screen == .home && model.privacy.active && !model.privacy.locked) {
                while model.screen == .home && model.privacy.active && !model.privacy.locked && !Task.isCancelled {
                    await model.outbox.sync(model)
                    await model.refreshCachedOverview()
                    do { try await Task.sleep(for: .seconds(20)) }
                    catch { return }
                }
            }
            .task {
                if model.screen == .starting { await model.restore() }
            }
        }
    }
}
