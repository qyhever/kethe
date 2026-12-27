import Foundation
import Testing
@testable import Kethe

struct CategoryTreeTests {
    @Test func categoryIconsForManagementAndEntry() throws {
        let parent = "<svg viewBox='0 0 24 24'><circle cx='12' cy='12' r='8'/></svg>"
        let child = "<svg viewBox='0 0 24 24'><rect width='16' height='16'/></svg>"
        let data = Data("""
        [{"id":"a","name":"甲","categoryType":1,"isEnabled":true,"svgContent":"\(parent)","children":[
          {"id":"b","name":"乙","categoryType":1,"isEnabled":true,"svgContent":"\(child)"}]}]
        """.utf8)
        func check<Node: CategoryNode & Decodable>(_ type: Node.Type) throws {
            let rows = try JSONDecoder().decode([Node].self, from: data)
            let tree = CategoryTree(rows, kind: .expense)
            #expect(tree.node("a")?.svgContent == parent)
            #expect(tree.node("b")?.svgContent == child)
        }
        try check(DirectoryItem.self)
        try check(Kethe.Category.self)
    }

    @Test func scopesAndFiltersBothLevels() throws {
        let data = Data("""
        [{"id":"a","name":"甲","categoryType":1,"isEnabled":true,"children":[
          {"id":"b","name":"乙","categoryType":1,"isEnabled":true},
          {"id":"c","name":"丙","categoryType":1,"isEnabled":false},
          {"id":"d","name":"丁","categoryType":2,"isEnabled":true}]},
         {"id":"e","name":"戊","categoryType":2,"isEnabled":true},
         {"id":"f","name":"己","categoryType":1,"isEnabled":false,"children":[
          {"id":"g","name":"庚","categoryType":1,"isEnabled":true}]}]
        """.utf8)
        let categories = try JSONDecoder().decode([Kethe.Category].self, from: data)
        let rows = try JSONDecoder().decode([DirectoryItem].self, from: data)
        let tree = CategoryTree(categories, kind: .expense)
        #expect(tree.initialExpansion == ["a"])
        #expect(tree.choices.map(\.name) == ["甲", "甲 / 乙"])
        #expect(tree.node("g") == nil)
        #expect(CategoryTree(rows, kind: .expense).choices.map(\.id) == ["a", "b"])
        #expect(CategoryTree(rows, kind: .income).choices.map(\.id) == ["e"])
        #expect(CategoryTree(rows, kind: .transfer).roots.isEmpty)
        #expect(CategoryTree(rows, kind: nil).choices.map(\.id) == ["a", "b", "e"])
        var draft = DirectoryDraft(rows[0])
        draft.parent = "x"
        #expect(throws: APIError.self) { _ = try draft.body(.category, icons: [], option: nil) }
        draft.parent = ""
        draft.sortOrder = "3"
        let encoded = try draft.body(.category, icons: [], option: nil)
        let payload = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        #expect(payload["sortOrder"] as? Int == 3)
        #expect(payload["parentId"] is NSNull)
    }

    #if DEBUG
    @MainActor @Test func recordTwiceEditDeleteAndTransfer() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let api = API(baseURL: URL(string: "https://fixture.example.org")!, transport: RecordingFixture())
        let repo = Repository(api: api, store: FixtureStore(), offline: OfflineStore(memoryOnly: true))
        let model = AppModel(repository: repo, defaults: defaults)
        await model.restore()
        let ledger = try #require(model.selected)
        let editor = EntryEditorModel()
        await editor.load(repo, ledger: ledger, original: nil)
        #expect(!editor.dirty)
        editor.draft.amount = "32.50"
        editor.draft.remark = "保留备注"
        editor.draft.categoryId = "3"
        editor.selectSource("2")
        #expect(editor.draft.remark == "保留备注" && editor.draft.amount == "32.50")
        #expect(editor.dirty)
        let first = await editor.save(model: model, ledger: ledger, original: nil, more: true)
        #expect(first && !editor.dirty && editor.draft.amount.isEmpty && editor.draft.remark.isEmpty)
        let entry = try await repo.entry("9", ledger: ledger)
        #expect(entry.categoryId == "3" && entry.accountId == "2")
        #expect(model.balances.last?.currentBalance.input == "-32.50")
        let editing = EntryEditorModel()
        await editing.load(repo, ledger: ledger, original: entry)
        editing.draft.amount = "30"
        let edited = await editing.save(model: model, ledger: ledger, original: entry)
        #expect(edited && model.balances.last?.currentBalance.input == "-30.00")
        try await repo.delete(entry, ledger: ledger)
        await model.entriesChanged(in: ledger)
        #expect(model.balances.last?.currentBalance.input == "0.00")

        editor.changeKind(.transfer)
        editor.draft.amount = "50"
        editor.draft.targetAccountId = editor.draft.accountId
        #expect(!editor.valid)
        editor.selectSource("1")
        #expect(editor.valid)
        let saved = await editor.save(model: model, ledger: ledger, original: nil)
        let duplicate = await editor.save(model: model, ledger: ledger, original: nil)
        #expect(saved && !duplicate)
        #expect(model.balances.map(\.currentBalance.input) == ["-50.00", "50.00"])
        let result = try await repo.overview(ledgerID: ledger.id)
        #expect(result.month.expense.input == "0.00" && result.month.income.input == "0.00")
        #expect(result.recent.list.count == 1)
    }
    #endif
}
