import XCTest

/// Ledger v7.1 · 按钮级真实 UI 交互测试
/// 覆盖用户最关心的两条链路：记一笔保存 + 重启持久化；示例数据重置 + 一键清空 + 重启保持空白。
final class XiaoManUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDownWithError() throws {
        app?.terminate()
        app = nil
    }

    // MARK: - Helpers

    private func launch(reset: Bool) -> XCUIApplication {
        let application = XCUIApplication()
        application.launchArguments = [
            "-xm.didOnboarding", "YES",
            "-AppleLanguages", "(zh-Hans)",
            "-AppleLocale", "zh_CN"
        ]
        if reset {
            application.launchEnvironment["LEDGER_UI_TEST_RESET"] = "1"
        }
        application.launch()
        return application
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func tabButton(_ title: String) -> XCUIElement {
        let tabBarButton = app.tabBars.buttons[title]
        if tabBarButton.exists { return tabBarButton }
        return app.buttons.matching(NSPredicate(format: "label == %@", title)).firstMatch
    }

    private func tapTab(_ title: String, file: StaticString = #filePath, line: UInt = #line) {
        // iOS 26 的 Liquid Glass Tab Bar 会在向下滚动时自动收起（悬浮成当前页签小胶囊）。
        // 若目标页签暂不可见，先向上滑回顶部，把 Tab Bar 展开后再点击。
        var button = tabButton(title)
        if !button.waitForExistence(timeout: 3) {
            for _ in 0..<5 {
                app.swipeDown()
                button = tabButton(title)
                if button.exists { break }
            }
        }
        XCTAssertTrue(button.waitForExistence(timeout: 10), "找不到底部页签：\(title)", file: file, line: line)
        button.tap()
    }

    /// 直接轮询元素 label，而不是 XCTNSPredicateExpectation：冷启动模拟器偶尔首屏快照 >10s，
    /// KVO 谓词等待容易在元素刚出现时误判超时；轮询 + 45s 预算对新模拟器更稳。
    @discardableResult
    private func waitForExpenseLabel(_ expected: String, timeout: TimeInterval = 45, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let label = element("home.monthExpense")
        let deadline = Date().addingTimeInterval(timeout)
        var last = "<不存在>"
        while Date() < deadline {
            if label.exists {
                let value = label.label
                last = value
                if value == expected { return label }
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        }
        // 再给一次最终快照机会，避免恰好在截止瞬间刷新
        if label.exists {
            last = label.label
            if last == expected { return label }
        }
        XCTFail("首页本月支出应为 \(expected)，实际：\(last)", file: file, line: line)
        return label
    }

    private func scrollToHittable(_ target: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let maxSwipes = 12
        for _ in 0..<maxSwipes {
            if target.exists {
                let frame = target.frame
                let screenHeight = app.frame.height
                let clearOfTabBar = frame.midY > 90 && frame.midY < screenHeight - 150
                if target.isHittable && clearOfTabBar { return }
            }
            app.swipeUp()
        }
        XCTAssertTrue(target.exists && target.isHittable, "滚动后控件仍不可点击", file: file, line: line)
    }

    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    // MARK: - 记一笔 → 首页金额变化 → 杀掉重启仍保留

    func testAddExpenseThenPersistsAcrossRelaunch() {
        app = launch(reset: true)

        // 干净环境：首页本月支出从 0 开始
        waitForExpenseLabel("本月支出 ¥0.00")

        tapTab("记一笔")
        for key in ["1", "2", "5"] {
            let keyButton = element("add.key.\(key)")
            XCTAssertTrue(keyButton.waitForExistence(timeout: 8), "找不到数字键 \(key)")
            keyButton.tap()
        }

        let saveButton = element("add.save")
        XCTAssertTrue(saveButton.waitForExistence(timeout: 5), "找不到保存按钮")
        saveButton.tap()
        attachScreenshot("记一笔-保存后")

        // 保存后回到首页，本月支出应变为 125.00
        waitForExpenseLabel("本月支出 ¥125.00")

        // 账单页应能看到这笔 125.00
        tapTab("账单")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "125.00")).firstMatch.waitForExistence(timeout: 8),
                      "账单页没有出现刚保存的 125.00")

        // 杀掉进程重新打开（不重置），验证本地持久化
        app.terminate()
        app = launch(reset: false)
        waitForExpenseLabel("本月支出 ¥125.00")
        attachScreenshot("重启后-仍为125")
    }

    // MARK: - 重置示例数据 → 首页金额非 0 → 一键清空 → 首页归零 → 重启仍为空白

    func testResetSampleThenClearAllPersists() {
        app = launch(reset: true)
        waitForExpenseLabel("本月支出 ¥0.00")

        tapTab("我的")

        // 1. 重置示例数据
        let resetButton = element("profile.resetSample")
        scrollToHittable(resetButton)
        resetButton.tap()

        let resetAlert = app.alerts["重置示例数据？"]
        XCTAssertTrue(resetAlert.waitForExistence(timeout: 6), "未弹出重置示例确认框")
        resetAlert.buttons["重置为示例数据"].tap()
        XCTAssertFalse(resetAlert.waitForExistence(timeout: 2), "重置确认框未关闭")

        tapTab("首页")
        let expenseLabel = element("home.monthExpense")
        XCTAssertTrue(expenseLabel.waitForExistence(timeout: 8), "首页本月支出元素不存在")
        XCTAssertNotEqual(expenseLabel.label, "本月支出 ¥0.00", "重置示例后本月支出不应为 0")
        XCTAssertTrue(expenseLabel.label.hasPrefix("本月支出 ¥"), "首页本月支出格式异常：\(expenseLabel.label)")
        attachScreenshot("重置示例后-首页")

        // 2. 清空全部数据
        tapTab("我的")
        let clearButton = element("profile.clearAll")
        scrollToHittable(clearButton)
        clearButton.tap()

        let clearAlert = app.alerts["清空全部数据？"]
        XCTAssertTrue(clearAlert.waitForExistence(timeout: 6), "未弹出清空全部确认框")
        clearAlert.buttons["清空全部"].tap()

        tapTab("首页")
        waitForExpenseLabel("本月支出 ¥0.00")
        attachScreenshot("清空全部后-首页归零")

        // 我的页头部应回到非示例文案
        tapTab("我的")
        for _ in 0..<6 { app.swipeDown() }
        XCTAssertTrue(app.staticTexts["每一笔都算数，小得盈满"].waitForExistence(timeout: 8),
                      "清空后我的页仍显示示例数据提示")

        // 3. 杀掉重启，仍保持空白账本
        app.terminate()
        app = launch(reset: false)
        waitForExpenseLabel("本月支出 ¥0.00")
        tapTab("我的")
        XCTAssertTrue(app.staticTexts["每一笔都算数，小得盈满"].waitForExistence(timeout: 8),
                      "重启后账本又变回示例状态")
        attachScreenshot("重启后-仍为空白账本")
    }

    // MARK: - 四个主页面真实点击切换，不闪退

    func testMainTabsSwitchWithoutCrash() {
        app = launch(reset: true)
        waitForExpenseLabel("本月支出 ¥0.00")

        for title in ["账单", "统计", "我的", "首页"] {
            tapTab(title)
            XCTAssertTrue(app.state == .runningForeground, "切换到 \(title) 后 App 不在前台")
        }
        XCTAssertTrue(element("home.monthExpense").waitForExistence(timeout: 5), "回到首页失败")
    }
}