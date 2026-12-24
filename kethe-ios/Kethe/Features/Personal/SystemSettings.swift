import SwiftUI
@preconcurrency import UserNotifications

struct SystemSettings: View {
    let model: AppModel
    @State private var time = Calendar.current.date(bySettingHour: 20, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var enabled = false
    @State private var busy = true
    @State private var error: String?
    private let identifier = "kethe.daily"

    var body: some View {
        Form {
            Section("隐私") {
                Toggle("应用锁", isOn: Binding(get: { model.privacy.enabled }, set: { value in
                    Task {
                        await model.privacy.authenticate(setting: value)
                        if model.privacy.enabled { model.showAmounts = false }
                    }
                }))
                .disabled(model.privacy.context != nil)
                if let message = model.privacy.message { Text(message) }
                Toggle("桌面小组件显示金额", isOn: Binding(
                    get: { model.showAmounts }, set: { model.showAmounts = $0 }
                )).disabled(model.privacy.enabled)
                Text("开启后，桌面会显示当前账本的本月收支。开启应用锁或退出登录会关闭金额显示。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("每日记账提醒") {
                DatePicker("提醒时间", selection: $time, displayedComponents: .hourAndMinute)
                Toggle("开启提醒", isOn: Binding(get: { enabled }, set: { apply($0) }))
                if enabled { Button("保存提醒时间") { apply(true) } }
            }.disabled(busy)
            if let error { Text(error).foregroundStyle(.red) }
        }
        .navigationTitle("隐私与提醒")
        .task { await reload() }
    }

    private func reload() async {
        let requests = await UNUserNotificationCenter.current().pendingNotificationRequests()
        let trigger = requests.first { $0.identifier == identifier }?.trigger as? UNCalendarNotificationTrigger
        enabled = trigger != nil
        if let date = trigger?.nextTriggerDate() { time = date }
        busy = false
    }

    private func apply(_ value: Bool) {
        guard !busy else { return }
        error = nil
        let center = UNUserNotificationCenter.current()
        if !value {
            center.removePendingNotificationRequests(withIdentifiers: [identifier])
            center.removeDeliveredNotifications(withIdentifiers: [identifier])
            enabled = false
            return
        }
        busy = true
        let components = Calendar.current.dateComponents([.hour, .minute], from: time)
        Task {
            defer { busy = false }
            do {
                guard try await center.requestAuthorization(options: [.alert, .sound]) else {
                    error = "请在系统设置中允许 Kethe 发送通知。"
                    return
                }
                let content = UNMutableNotificationContent()
                content.title = "记账提醒"
                content.body = "记得记录今天的收支。"
                content.sound = .default
                let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
                try await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
                enabled = true
            } catch { self.error = error.localizedDescription }
        }
    }
}
