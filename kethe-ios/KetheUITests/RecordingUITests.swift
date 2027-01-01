import XCTest

final class RecordingUITests: XCTestCase {
    @MainActor
    func testExportPreview() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-KetheUITesting", "-FlowSample", "-AppleLanguages", "(zh-Hans)"]
        app.launch()
        for label in ["我的", "数据导出"] {
            let button = app.buttons[label].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 6), label)
            if !button.isHittable { app.scrollViews.firstMatch.swipeUp() }
            button.tap()
        }
        let generate = app.buttons["export.generate"]
        XCTAssertTrue(app.staticTexts["共 3 笔流水"].waitForExistence(timeout: 6))
        XCTAssertTrue(generate.isEnabled)
        app.segmentedControls.buttons["收入"].tap()
        XCTAssertTrue(app.staticTexts["当前条件下暂无流水"].waitForExistence(timeout: 6))
        XCTAssertFalse(generate.isEnabled)
    }

    @MainActor
    func testNewLedgerTemplatePicker() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-KetheUITesting", "-AppleLanguages", "(zh-Hans)"]
        app.launch()

        for label in ["测试账本", "账本管理", "新增"] {
            let button = app.buttons[label].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 6), label)
            button.tap()
        }
        XCTAssertTrue(app.staticTexts["账本模板"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["账本名称"].exists)
        let standard = app.buttons.matching(NSPredicate(format: "label CONTAINS '生活、家庭、个人'")).firstMatch
        XCTAssertTrue(standard.waitForExistence(timeout: 6))
        standard.tap()
        let picker = app.navigationBars["选择账本模板"]
        XCTAssertTrue(picker.waitForExistence(timeout: 6))
        let simple = app.buttons.matching(NSPredicate(format: "label CONTAINS '日常、极简'")).firstMatch
        XCTAssertTrue(simple.waitForExistence(timeout: 6))
        simple.tap()
        XCTAssertTrue(picker.waitForNonExistence(timeout: 6))
        XCTAssertTrue(simple.exists)
        XCTAssertFalse(standard.exists)
    }

    @MainActor
    func testSettingsPasswordReset() {
        continueAfterFailure = false
        for style in ["Light", "Dark"] {
            let app = XCUIApplication()
            app.launchArguments += ["-KetheUITesting", "-HomeSample", "-AppleLanguages", "(zh-Hans)", "-" + style]
            app.launch()
            func tap(_ label: String) {
                let button = app.buttons[label].firstMatch
                XCTAssertTrue(button.waitForExistence(timeout: 6), label)
                button.tap()
            }
            tap("我的")
            tap("设置")
            tap("账号与安全")
            tap("重置密码")
            XCTAssertTrue(app.buttons["发送验证码"].waitForExistence(timeout: 6))
            XCTAssertTrue(app.staticTexts["通过邮箱验证码重置你的账户密码"].exists)
            XCTAssertTrue(app.staticTexts["xiaoman@example.com"].exists)
            XCTAssertTrue(app.textFields["请输入验证码"].exists)
            XCTAssertFalse(app.buttons["确认重置"].isEnabled)
            XCTAssertFalse(app.buttons["返回登录"].exists)
            let image = XCTAttachment(screenshot: app.screenshot())
            image.name = "ResetPassword-" + style
            image.lifetime = .keepAlways
            add(image)
            tap("显示密码")
            XCTAssertTrue(app.textFields["请输入新密码"].exists)
            XCTAssertTrue(app.secureTextFields["请再次输入新密码"].exists)
            tap("隐藏密码")
            XCTAssertTrue(app.secureTextFields["请输入新密码"].exists)
        }
    }

    @MainActor
    func testPersonalManagementAndLogout() {
        continueAfterFailure = false
        for style in ["Light", "Dark"] {
            let app = XCUIApplication()
            app.launchArguments += ["-KetheUITesting", "-FlowSample", "-AppleLanguages", "(zh-Hans)", "-" + style]
            app.launch()
            func tap(_ id: String) {
                let button = app.buttons[id].firstMatch
                XCTAssertTrue(button.waitForExistence(timeout: 6), id)
                if !button.isHittable { app.scrollViews.firstMatch.swipeUp() }
                button.tap()
            }
            func back() { app.navigationBars.buttons.firstMatch.tap() }
            func capture(_ name: String) {
                let image = XCTAttachment(screenshot: app.screenshot())
                image.name = name + "-" + style
                image.lifetime = .keepAlways
                add(image)
            }
            tap("我的")
            XCTAssertTrue(app.buttons["personal.profile"].waitForExistence(timeout: 6))
            capture("Personal")
            tap("personal.profile")
            XCTAssertTrue(app.navigationBars["个人资料"].waitForExistence(timeout: 6))
            back()
            tap("设置")
            tap("账号与安全")
            tap("重置密码")
            XCTAssertTrue(app.buttons["发送验证码"].waitForExistence(timeout: 6))
            back()
            tap("登录设备")
            XCTAssertTrue(app.staticTexts["iPhone"].waitForExistence(timeout: 6))
            back()
            back()
            back()
            tap("账户设置")
            XCTAssertTrue(app.buttons["directory.1"].waitForExistence(timeout: 6))
            capture("Accounts")
            tap("新增")
            tap("现金")
            XCTAssertTrue(app.navigationBars["账户信息"].waitForExistence(timeout: 6))
            XCTAssertFalse(app.buttons["保存"].isEnabled)
            back()
            back()
            tap("directory.1")
            XCTAssertTrue(app.staticTexts["默认账户或任一账本中有过流水的账户只能停用。"].waitForExistence(timeout: 6))
            back()
            back()
            tap("项目设置")
            tap("directory.10")
            XCTAssertTrue(app.staticTexts["100%"].waitForExistence(timeout: 6))
            capture("Project")
            tap("项目流水")
            XCTAssertTrue(app.buttons["entry.8"].waitForExistence(timeout: 6))
            XCTAssertFalse(app.buttons["entry.9"].exists)
            back()
            back()
            back()
            app.terminate()
        }
    }

    @MainActor
    func testLogoutAndLoginNavigation() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-KetheUITesting", "-FlowSample", "-AppleLanguages", "(zh-Hans)"]
        app.launch()
        func tap(_ id: String) {
            let button = app.buttons[id].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 6), id)
            if !button.isHittable { app.scrollViews.firstMatch.swipeUp() }
            button.tap()
        }
        tap("我的")
        tap("personal.logout")
        tap("取消")
        tap("personal.logout")
        tap("退出登录")
        XCTAssertTrue(app.staticTexts["认真生活，从一笔开始"].waitForExistence(timeout: 6))
        func capture(_ name: String) {
            let image = XCTAttachment(screenshot: app.screenshot())
            image.name = name
            image.lifetime = .keepAlways
            add(image)
        }
        capture("Login")
        tap("显示密码")
        XCTAssertTrue(app.textFields["请输入密码"].exists)
        tap("隐藏密码")
        XCTAssertTrue(app.secureTextFields["请输入密码"].exists)
        tap("立即注册")
        XCTAssertTrue(app.secureTextFields["设置密码"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.textFields["请输入验证码"].exists)
        XCTAssertFalse(app.buttons["发送验证码"].isEnabled)
        XCTAssertFalse(app.buttons["注册"].isEnabled)
        capture("Register")
        tap("去登录")
        tap("忘记密码？")
        XCTAssertTrue(app.navigationBars["忘记密码"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.secureTextFields["请输入新密码"].exists)
        XCTAssertTrue(app.secureTextFields["请再次输入新密码"].exists)
        XCTAssertFalse(app.buttons["确认重置"].isEnabled)
        capture("ForgotPassword")
        tap("返回登录")
        XCTAssertTrue(app.buttons["立即注册"].waitForExistence(timeout: 6))
    }

    @MainActor
    func testSwipeDeleteEntry() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-KetheUITesting", "-FlowSample", "-AppleLanguages", "(zh-Hans)"]
        app.launch()
        XCTAssertTrue(app.buttons["流水"].waitForExistence(timeout: 6))
        app.buttons["流水"].tap()
        let entry = app.buttons["entry.9"]
        XCTAssertTrue(entry.waitForExistence(timeout: 6))
        for action in ["取消", "确认删除"] {
            entry.swipeLeft()
            app.buttons["删除"].firstMatch.tap()
            let alert = app.alerts["删除流水？"]
            XCTAssertTrue(alert.waitForExistence(timeout: 3))
            alert.buttons[action].tap()
            if action == "取消" { XCTAssertTrue(entry.isHittable) }
        }
        XCTAssertTrue(entry.waitForNonExistence(timeout: 6))
        XCTAssertTrue(app.buttons["entry.8"].exists)
    }

    @MainActor
    func testFlowDisclosure() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-KetheUITesting", "-FlowSample", "-AppleLanguages", "(zh-Hans)"]
        app.launch()
        XCTAssertTrue(app.buttons["流水"].waitForExistence(timeout: 6))
        app.buttons["流水"].tap()
        let date = DateFormatter()
        date.timeZone = TimeZone(identifier: "Asia/Shanghai")
        date.locale = Locale(identifier: "en_US_POSIX")
        date.dateFormat = "yyyy-MM"
        let key = date.string(from: Date())
        let year = app.buttons["flow." + String(key.prefix(4))]
        let month = app.buttons["flow." + key]
        let entry = app.buttons["entry.9"]
        XCTAssertTrue(entry.waitForExistence(timeout: 6))
        XCTAssertTrue(entry.label.contains("测试餐饮 · 午餐"))
        XCTAssertTrue(entry.label.contains("12:30 · 现金"))
        XCTAssertTrue(entry.label.contains("小明 · 食堂 · 午餐 · 牛肉饭"))
        XCTAssertTrue(year.label.contains("56.50"))
        month.tap()
        XCTAssertFalse(entry.exists)
        year.tap()
        XCTAssertFalse(month.exists)
        year.tap()
        XCTAssertTrue(month.exists)
        XCTAssertFalse(entry.exists)
        month.tap()
        XCTAssertTrue(entry.waitForExistence(timeout: 3))
    }

    @MainActor
    func testLunchFilterAndReset() {
        continueAfterFailure = false
        for style in ["Light", "Dark"] { checkLunchFilter(style) }
    }

    @MainActor
    private func checkLunchFilter(_ style: String) {
        let app = XCUIApplication()
        app.launchArguments += ["-KetheUITesting", "-FlowSample", "-AppleLanguages", "(zh-Hans)", "-" + style]
        app.launch()
        func tap(_ label: String) {
            let button = app.buttons[label].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 6), label)
            button.tap()
        }
        func capture(_ name: String) {
            let image = XCTAttachment(screenshot: app.screenshot())
            image.name = name + "-" + style
            image.lifetime = .keepAlways
            add(image)
        }
        tap("流水")
        XCTAssertTrue(app.buttons["entry.9"].waitForExistence(timeout: 6))
        capture("Flow")
        tap("筛选")
        let category = app.buttons["filter.分类"]
        XCTAssertTrue(category.waitForExistence(timeout: 6))
        capture("Filters")
        tap("支出")
        tap("filter.分类")
        tap("午餐")
        XCTAssertEqual(app.buttons["测试餐饮"].value as? String, "部分选中")
        capture("Category-Partial")
        tap("完成")
        let amount = app.textFields["最低金额"]
        if !amount.isHittable { app.scrollViews.firstMatch.swipeUp() }
        amount.tap()
        amount.typeText("20")
        tap("应用筛选")
        XCTAssertTrue(app.staticTexts["共 1 笔"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["entry.9"].exists)
        XCTAssertTrue(app.buttons["entry.9"].label.contains("32.50"))
        tap("筛选")
        tap("filter.分类")
        XCTAssertEqual(app.buttons["测试餐饮"].value as? String, "部分选中")
        tap("完成")
        tap("重置")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.5)).tap()
        XCTAssertTrue(app.staticTexts["共 1 笔"].waitForExistence(timeout: 6))
        tap("筛选")
        tap("重置")
        tap("应用筛选")
        XCTAssertTrue(app.staticTexts["共 3 笔"].waitForExistence(timeout: 6))
        app.terminate()
    }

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
        XCTAssertTrue(app.buttons["设置"].waitForExistence(timeout: 6))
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
        XCTAssertTrue(app.staticTexts["测试账本 · 图表"].waitForExistence(timeout: 6))
        tap("账单")
        XCTAssertTrue(app.staticTexts["测试账本 · 账单"].waitForExistence(timeout: 6))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        let year = calendar.component(.year, from: Date()) - 1
        tap(String(year + 1) + " 年")
        tap(String(year))
        let previous = app.buttons[String(year) + " 年"]
        XCTAssertTrue(app.staticTexts["这一年暂无账单"].waitForExistence(timeout: 6))
        XCTAssertTrue(previous.waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["记一笔"].exists)
        tap("首页")
        tap("记一笔")
        tap("取消")
        tap("我的")
        XCTAssertTrue(app.buttons["设置"].waitForExistence(timeout: 6))
        tap("账单")
        XCTAssertTrue(previous.waitForExistence(timeout: 6))
        tap("首页")
        tap("测试账本")
        tap("历史账本（归档）")
        XCTAssertTrue(app.buttons["历史账本"].waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["记一笔"].isEnabled)
        tap("账单")
        XCTAssertTrue(app.staticTexts["历史账本 · 账单"].waitForExistence(timeout: 6))
        XCTAssertFalse(previous.exists)
        XCTAssertFalse(app.buttons["记一笔"].exists)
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
            app.navigationBars.firstMatch.buttons.element(boundBy: 0).tap()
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
        tap("放弃修改")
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
        tap("午餐")
        tap("保存")
        let recent = app.buttons["recent.9"]
        XCTAssertTrue(recent.waitForExistence(timeout: 6))
        XCTAssertTrue(recent.label.contains("35.20"))
        recent.tap()
        XCTAssertTrue(app.navigationBars["测试账本 · 编辑流水"].waitForExistence(timeout: 6))
        tap("清空")
        tap("amount.3")
        tap("amount.0")
        tap("保存")
        XCTAssertTrue(recent.waitForExistence(timeout: 6))
        XCTAssertTrue(recent.label.contains("30.00"))
        recent.tap()
        tap("删除流水")
        tap("确认删除")
        XCTAssertTrue(app.staticTexts["还没有流水"].waitForExistence(timeout: 6))
        XCTAssertFalse(recent.exists)
    }

    @MainActor
    func testCategoryPickers() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-KetheUITesting", "-HomeSample", "-CategoryIcons", "-AppleLanguages", "(zh-Hans)"]
        app.launch()
        func tap(_ label: String) {
            let button = app.buttons[label].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 6), label)
            button.tap()
        }
        tap("我的")
        tap("分类设置")
        tap("新增分类")
        let parent = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '上级分类'")).firstMatch
        XCTAssertTrue(parent.waitForExistence(timeout: 6))
        parent.tap()
        tap("测试餐饮")
        XCTAssertTrue(app.navigationBars["选择上级分类"].waitForNonExistence(timeout: 6))
        XCTAssertTrue(parent.label.contains("测试餐饮"))
        tap("图标")
        tap("交通")
        XCTAssertFalse(app.buttons["餐具"].exists)
        tap("公交车")
        XCTAssertTrue(app.navigationBars["选择图标"].waitForNonExistence(timeout: 6))
        tap("图标")
        XCTAssertTrue(app.buttons["公交车"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["公交车"].isSelected)
        app.navigationBars["选择图标"].buttons["取消"].tap()
        XCTAssertTrue(app.navigationBars["新增分类"].waitForExistence(timeout: 6))
        XCTAssertTrue(parent.label.contains("测试餐饮"))
    }

    @MainActor
    func testCategoryAndTallyAppearance() {
        continueAfterFailure = false
        for style in ["Light", "Dark"] {
            let app = XCUIApplication()
            app.launchArguments += ["-KetheUITesting", "-HomeSample", "-AppleLanguages", "(zh-Hans)", "-" + style]
            app.launch()
            func tap(_ label: String) {
                let button = app.buttons[label].firstMatch
                XCTAssertTrue(button.waitForExistence(timeout: 6), label)
                button.tap()
            }
            func capture(_ name: String) {
                let image = XCTAttachment(screenshot: app.screenshot())
                image.name = name + "-" + style
                image.lifetime = .keepAlways
                add(image)
            }
            tap("记一笔")
            XCTAssertTrue(app.buttons["entry.category"].waitForExistence(timeout: 6))
            capture("Tally")
            tap("取消")
            tap("我的")
            tap("分类设置")
            XCTAssertTrue(app.buttons["午餐"].waitForExistence(timeout: 6))
            capture("Categories")
            // Tap the padding above and below the chevron, close to the trailing edge.
            let center = CGVector(dx: 0.5, dy: 0.5)
            app.buttons["收起测试餐饮"].coordinate(withNormalizedOffset: center)
                .withOffset(CGVector(dx: 20, dy: -26)).tap()
            XCTAssertFalse(app.buttons["午餐"].exists)
            app.buttons["展开测试餐饮"].coordinate(withNormalizedOffset: center)
                .withOffset(CGVector(dx: 20, dy: 26)).tap()
            tap("午餐")
            XCTAssertTrue(app.navigationBars["编辑二级分类"].waitForExistence(timeout: 6))
            tap("取消")
            tap("管理")
            tap("排序测试餐饮")
            tap("下移")
            // The fixture rejects sorting to exercise rollback and retry.
            XCTAssertTrue(app.buttons["重试"].waitForExistence(timeout: 6))
            tap("重试")
            XCTAssertTrue(app.buttons["测试餐饮"].waitForExistence(timeout: 6))
            XCTAssertLessThan(app.buttons["测试餐饮"].frame.minY, app.buttons["交通"].frame.minY)
            app.terminate()
        }
    }

    @MainActor
    func testFirstAccountIcon() throws {
        try checkFirstAccountIcon(delaying: "-DelayedAccountIcons")
        try checkFirstAccountIcon(delaying: "-DelayedActivity")
    }

    @MainActor
    private func checkFirstAccountIcon(delaying response: String) throws {
        let app = XCUIApplication()
        app.launchArguments += ["-KetheUITesting", "-FlowSample", "-AccountIcons", response, "-AppleLanguages", "(zh-Hans)"]
        app.launch()
        app.buttons["图表"].tap()
        app.buttons["账户笔数"].tap()
        let row = app.buttons["activity.1"]
        XCTAssertTrue(row.waitForExistence(timeout: 6))

        // Sample the center of the cash icon without changing periods.
        let context = try XCTUnwrap(CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8,
                                             bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let pixel = try XCTUnwrap(context.data?.assumingMemoryBound(to: UInt8.self))
        let deadline = Date().addingTimeInterval(6)
        repeat {
            let image = row.screenshot().image
            let bitmap = try XCTUnwrap(image.cgImage)
            context.draw(bitmap, in: CGRect(x: -34, y: -image.size.height / 2,
                                            width: image.size.width, height: image.size.height))
            if pixel[0] < 65 && pixel[1] > 160 && pixel[2] < 180 { return }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        } while Date() < deadline
        XCTFail("首次进入未显示绿色现金图标 \(response)")
    }

    @MainActor
    func testReportPeriodSelection() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-KetheUITesting", "-FlowSample", "-AppleLanguages", "(zh-Hans)"]
        app.launch()
        func tap(_ label: String) {
            let button = app.buttons[label].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 6), label)
            button.tap()
        }
        func select(_ title: String) {
            tap("report.period")
            let option = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
            XCTAssertTrue(option.waitForExistence(timeout: 6))
            option.tap()
            XCTAssertTrue(app.buttons["report.period"].label.contains(title))
        }
        tap("图表")
        select("上月")
        XCTAssertTrue(app.staticTexts["暂无数据"].waitForExistence(timeout: 6))
        tap("周")
        select("上周")
        tap("账户笔数")
        XCTAssertTrue(app.buttons["report.period"].label.contains("上周"))
        tap("年")
        select("去年")
        tap("月")
        XCTAssertTrue(app.buttons["report.period"].label.contains("上月"))
        tap("report.period")
        tap("取消")
        XCTAssertTrue(app.buttons["report.period"].label.contains("上月"))
    }

    @MainActor
    func testReportDrillDownAndAppearance() {
        continueAfterFailure = false
        for style in ["Light", "Dark"] {
            let app = XCUIApplication()
            app.launchArguments += ["-KetheUITesting", "-FlowSample", "-HomeSample", "-AppleLanguages", "(zh-Hans)", "-" + style]
            app.launch()
            func tap(_ label: String) {
                let button = app.buttons[label].firstMatch
                XCTAssertTrue(button.waitForExistence(timeout: 6), label)
                button.tap()
            }
            func capture(_ name: String) {
                let image = XCTAttachment(screenshot: app.screenshot())
                image.name = name + "-" + style
                image.lifetime = .keepAlways
                add(image)
            }
            tap("图表")
            XCTAssertTrue(app.buttons["category.2"].waitForExistence(timeout: 6))
            let ranking = app.buttons["ranking.2"]
            XCTAssertTrue(ranking.waitForExistence(timeout: 6))
            XCTAssertTrue(ranking.label.contains("第1名"), ranking.label)
            XCTAssertTrue(app.buttons["ranking.5"].label.contains("第2名"))
            XCTAssertTrue(ranking.label.contains("89.4%"), ranking.label)
            capture("Chart")
            app.scrollViews.firstMatch.swipeUp()
            capture("Ranking")
            app.scrollViews.firstMatch.swipeDown()
            tap("收入")
            XCTAssertTrue(app.staticTexts["暂无数据"].waitForExistence(timeout: 6))
            tap("支出")
            tap("chart.account")
            tap("现金")
            tap("周")
            tap("category.2")
            XCTAssertTrue(app.staticTexts["共 2 笔"].waitForExistence(timeout: 6))
            app.navigationBars.firstMatch.buttons.element(boundBy: 0).tap()
            XCTAssertTrue(app.buttons["周"].isSelected)
            XCTAssertTrue(app.buttons["chart.account"].label.contains("现金"))
            tap("账户笔数")
            tap("activity.2")
            XCTAssertTrue(app.staticTexts["共 1 笔"].waitForExistence(timeout: 6))
            XCTAssertTrue(app.buttons["entry.8"].exists)
            app.navigationBars.firstMatch.buttons.element(boundBy: 0).tap()
            tap("年")
            XCTAssertTrue(app.buttons["activity.1"].waitForExistence(timeout: 6))
            app.navigationBars.firstMatch.buttons.element(boundBy: 0).tap()
            XCTAssertTrue(app.buttons["年"].isSelected)
            tap("账单")
            XCTAssertTrue(app.staticTexts["本年结余"].waitForExistence(timeout: 6))
            capture("Bill")
            app.terminate()
        }
    }

    @MainActor
    func testBillMonthAndContinuousEntry() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-KetheUITesting", "-AppleLanguages", "(zh-Hans)"]
        app.launch()
        func tap(_ label: String) {
            let button = app.buttons[label].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 6), label)
            button.tap()
        }
        tap("记一笔")
        tap("amount.8")
        tap("entry.category")
        tap("午餐")
        tap("再记一笔")
        XCTAssertTrue(app.staticTexts["已保存"].waitForExistence(timeout: 6))
        tap("amount.2")
        tap("保存")
        tap("账单")
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Asia/Shanghai")
        formatter.dateFormat = "yyyy-MM"
        let month = "bill." + formatter.string(from: Date())
        let row = app.buttons[month]
        XCTAssertTrue(row.waitForExistence(timeout: 6))
        if !row.isHittable { app.scrollViews.firstMatch.swipeUp() }
        XCTAssertTrue(row.label.contains("-10.00"))
        tap(month)
        tap("entry.9")
        tap("删除流水")
        tap("确认删除")
        XCTAssertTrue(app.staticTexts["共 1 笔"].waitForExistence(timeout: 6))
        tap("新增流水")
        tap("amount.1")
        tap("取消")
        tap("放弃修改")
        XCTAssertTrue(app.staticTexts["共 1 笔"].waitForExistence(timeout: 6))
    }
}
