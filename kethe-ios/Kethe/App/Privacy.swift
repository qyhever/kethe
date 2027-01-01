import LocalAuthentication
import SwiftUI

@MainActor @Observable
final class Privacy {
    private(set) var enabled = UserDefaults.standard.bool(forKey: "appLock")
    private(set) var locked = UserDefaults.standard.bool(forKey: "appLock")
    private(set) var active = false
    private(set) var context: LAContext?
    var message: String?
    private var shield: UIWindow?
    @ObservationIgnored private weak var previousWindow: UIWindow?

    func update(_ phase: ScenePhase) {
        active = phase == .active
        if phase == .background {
            context?.invalidate()
            context = nil
            locked = enabled
        }
        refreshShield()
    }

    // A separate window covers sheets, pushed views and system snapshots alike.
    private func refreshShield() {
        let shouldCover = locked || (enabled && !active)
        if !shouldCover {
            shield?.isHidden = true
            shield = nil
            previousWindow?.makeKey()
            previousWindow = nil
            return
        }
        guard shield == nil,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first
        else { return }
        previousWindow = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert + 1
        window.rootViewController = UIHostingController(rootView: LockScreen(privacy: self))
        window.makeKeyAndVisible()
        shield = window
    }

    func authenticate(setting: Bool? = nil) async {
        guard active, context == nil else { return }
        let request = LAContext()
        context = request
        message = nil
        defer { if context === request { context = nil } }
        let reason = setting == nil ? "解锁 Kethe" : "更改应用锁设置"
        let success = await withCheckedContinuation { continuation in
            request.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { success, _ in
                continuation.resume(returning: success)
            }
        }
        guard context === request else { return }
        guard success else {
            message = "验证未完成，请重试。"
            return
        }
        if let setting {
            enabled = setting
            UserDefaults.standard.set(setting, forKey: "appLock")
        }
        locked = false
        refreshShield()
    }
}

private struct LockScreen: View {
    let privacy: Privacy
    var body: some View {
        VStack(spacing: 16) {
            Label("Kethe", systemImage: "lock.fill").font(.title)
            if privacy.locked && privacy.active {
                Button("解锁") { Task { await privacy.authenticate() } }
                    .buttonStyle(.borderedProminent)
                    .disabled(privacy.context != nil)
                if let message = privacy.message { Text(message) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemBackground).ignoresSafeArea())
        .accessibilityAddTraits(.isModal)
    }
}
