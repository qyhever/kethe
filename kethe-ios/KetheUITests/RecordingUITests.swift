import XCTest

final class RecordingUITests: XCTestCase {
    @MainActor
    func testHomeAppearance() {
        continueAfterFailure = false
        for style in ["Light", "Dark"] {
            let app = XCUIApplication()
            app.launchArguments += ["-KetheUITesting", "-HomeSample", "-AppleLanguages", "(zh-Hans)",
                                    "-" + style]
            app.launch()
            XCTAssertTrue(app.buttons["recent.9"].waitForExistence(timeout: 6))
            let image = XCTAttachment(screenshot: app.screenshot())
            image.name = "Home-" + style
            image.lifetime = .keepAlways
            add(image)
            app.terminate()
        }
    }

    @MainActor
    func testHomeScrollSurvivesTabAndSheet() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-KetheUITesting", "-HomeSample", "-AppleLanguages", "(zh-Hans)"]
        app.launch()
        let row = app.buttons["recent.9"]
        XCTAssertTrue(row.waitForExistence(timeout: 6))
        let initial = row.frame.minY
        app.scrollViews.firstMatch.swipeUp()
        let offset = row.frame.minY
        try XCTSkipIf(offset >= initial, "当前设备可完整展示样例，请在小屏模拟器验证滚动位置")
        app.buttons["我的"].tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 6))
        app.buttons["首页"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 6))
        XCTAssertEqual(row.frame.minY, offset, accuracy: 2)
        app.buttons["记一笔"].tap()
        XCTAssertTrue(app.buttons["取消"].waitForExistence(timeout: 6))
        app.buttons["取消"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 6))
        XCTAssertEqual(row.frame.minY, offset, accuracy: 2)
    }

    @MainActor
    func testTabsCancelAndArchivedLedger() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-KetheUITesting", "-AppleLanguages", "(zh-Hans)"]
        app.launch()

        func tap(_ label: String) {
            let button = app.buttons[label].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 6), label)
            button.tap()
        }

        tap("查看图表")
        XCTAssertTrue(app.navigationBars["测试账本 · 图表"].waitForExistence(timeout: 6))
        tap("账单")
        XCTAssertTrue(app.navigationBars["测试账本 · 账单"].waitForExistence(timeout: 6))
        tap("上一期")
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        let year = calendar.component(.year, from: Date()) - 1
        let previous = app.staticTexts[String(year)]
        XCTAssertTrue(previous.waitForExistence(timeout: 6))
        tap("记一笔")
        tap("取消")
        XCTAssertTrue(previous.waitForExistence(timeout: 6))
        tap("我的")
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 6))
        tap("账单")
        XCTAssertTrue(previous.waitForExistence(timeout: 6))
        tap("首页")
        tap("测试账本")
        tap("历史账本（归档）")
        XCTAssertTrue(app.buttons["历史账本"].waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["记一笔"].isEnabled)
        tap("账单")
        XCTAssertTrue(app.navigationBars["历史账本 · 账单"].waitForExistence(timeout: 6))
        XCTAssertFalse(previous.exists)
        XCTAssertFalse(app.buttons["记一笔"].isEnabled)
    }

    @MainActor
    func testHomePeriodAndSearchLinks() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-KetheUITesting", "-AppleLanguages", "(zh-Hans)"]
        app.launch()
        for period in ["今日", "本周"] {
            let card = app.buttons["home." + period]
            XCTAssertTrue(card.waitForExistence(timeout: 6))
            card.tap()
            XCTAssertTrue(app.staticTexts[period].waitForExistence(timeout: 6))
            app.buttons["完成"].tap()
        }
        let search = app.buttons["搜索流水"]
        XCTAssertTrue(search.waitForExistence(timeout: 6))
        search.tap()
        let field = app.textFields["搜索备注、分类、账户"]
        XCTAssertTrue(field.waitForExistence(timeout: 6))
        field.tap()
        field.typeText("32")
        XCTAssertTrue(app.staticTexts["没有符合条件的流水"].waitForExistence(timeout: 6))
    }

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
        XCTAssertTrue(app.navigationBars["编辑流水"].waitForExistence(timeout: 6))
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
