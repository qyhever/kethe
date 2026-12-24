import AppIntents
import SwiftUI

struct QuickEntryIntent: AppIntent {
    static let title: LocalizedStringResource = "记一笔"
    static let openAppWhenRun = true
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @MainActor
    func perform() async throws -> some IntentResult {
        QuickEntryRequest.shared.pending = true
        return .result()
    }
}

struct KetheShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: QuickEntryIntent(), phrases: [
            "用\(.applicationName)记一笔",
            "打开\(.applicationName)快速记账"
        ], shortTitle: "记一笔", systemImageName: "plus.circle")
    }
}

@MainActor @Observable
final class QuickEntryRequest {
    static let shared = QuickEntryRequest()
    var pending = false
}

struct QuickEntryView: View {
    let model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var target: Ledger?
    @State private var selecting = false

    var body: some View {
        NavigationStack {
            if let target {
                EntryEditor(model: model, ledger: target, original: nil, quick: true)
            } else {
                List {
                    if model.ledgers.isEmpty {
                        Text("没有可记账的账本")
                    }
                    ForEach(model.ledgers) { ledger in
                        Button(ledger.name) {
                            selecting = true
                            Task {
                                await model.select(ledger)
                                if model.selected == ledger { target = ledger }
                                selecting = false
                            }
                        }
                        .accessibilityIdentifier("quick.ledger." + ledger.id)
                    }
                }
                .disabled(selecting)
                .navigationTitle("选择记账账本")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("取消") { dismiss() }
                    }
                }
            }
        }
    }
}
