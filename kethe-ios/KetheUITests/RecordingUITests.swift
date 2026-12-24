import XCTest

final class RecordingUITests: XCTestCase {
    @MainActor
    func testQuickEntryRequiresConfirmation() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-KetheUITesting", "-QuickEntry", "-AppleLanguages", "(zh-Hans)"]
        app.launch()

        func tap(_ label: String) {
            let button = app.buttons[label].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 6), label)
            button.tap()
        }

        tap("quick.ledger.1")
        tap("amount.8")
        tap("entry.category")
        tap("测试餐饮")
        tap("核对")
        let alert = app.alerts["确认记账"]
        XCTAssertTrue(alert.waitForExistence(timeout: 6))
        for value in ["测试账本", "现金", "¥8"] {
            XCTAssertTrue(alert.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", value))
                .firstMatch.exists)
        }
        alert.buttons["取消"].tap()
        tap("取消")
        XCTAssertTrue(app.staticTexts["还没有流水"].waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["recent.9"].exists)
    }

    @MainActor
    func testCreateEditAndDeleteExpense() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-KetheUITesting", "-AppleLanguages", "(zh-Hans)"]
        app.launch()

        func tap(_ button: String) {
            let element = app.buttons[button].firstMatch
            XCTAssertTrue(element.waitForExistence(timeout: 6), button)
            element.tap()
        }

        guard app.buttons["测试账本"].waitForExistence(timeout: 6),
              app.staticTexts["还没有流水"].waitForExistence(timeout: 6) else {
            XCTFail("需要 Debug 内存账本")
            return
        }
        tap("记一笔")
        for digit in ["3", "5", ".", "2"] { tap("amount." + digit) }
        tap("entry.category")
        tap("测试餐饮")
        tap("保存")
        let recent = app.buttons["recent.9"]
        XCTAssertTrue(recent.waitForExistence(timeout: 6))
        XCTAssertTrue(recent.label.contains("35.20"))
        recent.tap()
        tap("编辑")
        tap("清空")
        tap("amount.3")
        tap("amount.0")
        tap("保存")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS '30.00'"))
            .firstMatch.waitForExistence(timeout: 6))
        tap("删除流水")
        tap("确认删除")
        XCTAssertTrue(app.staticTexts["还没有流水"].waitForExistence(timeout: 6))
        XCTAssertFalse(recent.exists)
    }
}
