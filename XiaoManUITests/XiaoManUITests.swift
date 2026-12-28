import XCTest
import CoreGraphics

/// Ledger v7.4 · 按钮级真实 UI 交互测试（27 条）
/// 覆盖：记一笔/编辑删除/重置清空/页签切换/一句话记账/搜索/预算/分类/备份校验/降低透明度 +
/// 数据健康修复/10 万压测/粗体文字/13 个业务中心/英文页签/体验与质量中心 7.4。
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

    private func launch(reset: Bool, route: String? = nil, language: String = "zh-Hans") -> XCUIApplication {
        let application = XCUIApplication()
        let appleLang = language == "en" ? "en" : "zh-Hans"
        let appleLocale = language == "en" ? "en_US" : "zh_CN"
        application.launchArguments = [
            "-xm.didOnboarding", "YES",
            "-xm.language", language,
            "-AppleLanguages", "(\(appleLang))",
            "-AppleLocale", appleLocale
        ]
        if reset {
            application.launchEnvironment["LEDGER_UI_TEST_RESET"] = "1"
        }
        if let route {
            // Debug 专用深链环境变量：Route 延迟 0.8s 打开，用于直达二级页面做交互验证
            application.launchEnvironment["LEDGER_SMOKE_ROUTE"] = "xiaoman://\(route)"
        }
        application.launch()
        return application
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func element(prefix: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix)).firstMatch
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

    private func waitForLabel(_ target: XCUIElement, contains text: String, timeout: TimeInterval = 15, file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(timeout)
        var last = "<不存在>"
        while Date() < deadline {
            if target.exists {
                last = target.label
                if target.label.contains(text) { return }
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        }
        XCTFail("元素文案应包含「\(text)」，实际：\(last)", file: file, line: line)
    }

    private func labelContaining(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    /// 更稳地拨动 SwiftUI Toggle：等滚动停稳、点右侧开关区域，未生效时自动重试，避免命中文字区域或动画吞掉点击
    private func switchToggle(_ target: XCUIElement, to expected: String, file: StaticString = #filePath, line: UInt = #line) {
        for attempt in 0..<3 {
            if !target.exists { RunLoop.current.run(until: Date().addingTimeInterval(0.5)) }
            if target.exists, ((target.value as? String) ?? "") == expected { return }
            if !target.isHittable { scrollToHittable(target, file: file, line: line) }
            RunLoop.current.run(until: Date().addingTimeInterval(0.6))
            if attempt == 0 {
                target.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
            } else {
                target.tap()
            }
            let deadline = Date().addingTimeInterval(2.5)
            while Date() < deadline {
                if target.exists, ((target.value as? String) ?? "") == expected { return }
                RunLoop.current.run(until: Date().addingTimeInterval(0.25))
            }
        }
        XCTFail("开关状态应为 \(expected)，实际：\((target.value as? String) ?? "<不存在>")", file: file, line: line)
    }

    private func scrollToHittable(_ target: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let maxSwipes = 14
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

    private func addExpense(keys: [String], expected: String, file: StaticString = #filePath, line: UInt = #line) {
        tapTab("记一笔")
        for key in keys {
            let keyButton = element("add.key.\(key)")
            XCTAssertTrue(keyButton.waitForExistence(timeout: 8), "找不到数字键 \(key)", file: file, line: line)
            keyButton.tap()
        }
        let saveButton = element("add.save")
        XCTAssertTrue(saveButton.waitForExistence(timeout: 5), "找不到保存按钮", file: file, line: line)
        saveButton.tap()
        waitForExpenseLabel(expected, file: file, line: line)
    }

    // MARK: 1. 记一笔 → 首页金额变化 → 杀掉重启仍保留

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

    // MARK: 2. 编辑账单 → 删除 → 重启仍归零

    func testEditAndDeleteExpenseThenPersists() {
        app = launch(reset: true)
        waitForExpenseLabel("本月支出 ¥0.00")
        addExpense(keys: ["6", "6"], expected: "本月支出 ¥66.00")

        tapTab("账单")
        let row = element(prefix: "bill.tx.")
        XCTAssertTrue(row.waitForExistence(timeout: 10), "账单页没有可点击的流水行")
        row.tap()

        let deleteButton = element("add.delete")
        XCTAssertTrue(deleteButton.waitForExistence(timeout: 8), "点击账单后未进入编辑面板")
        attachScreenshot("编辑账单-删除前")
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        deleteButton.tap()

        let confirmDelete = app.buttons["删除"].firstMatch
        XCTAssertTrue(confirmDelete.waitForExistence(timeout: 8), "未弹出删除确认")
        // 等确认弹窗完全弹出，避免动画期间点击被系统吞掉
        RunLoop.current.run(until: Date().addingTimeInterval(0.7))
        if !confirmDelete.isHittable { RunLoop.current.run(until: Date().addingTimeInterval(0.5)) }
        confirmDelete.tap()

        // 轮询等待 sheet 关闭，而不是立刻断言 exists（否则退场动画期间必现假失败）
        let closeDeadline = Date().addingTimeInterval(10)
        while Date() < closeDeadline && deleteButton.exists {
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        if deleteButton.exists && confirmDelete.exists {
            confirmDelete.tap()
            let retryDeadline = Date().addingTimeInterval(8)
            while Date() < retryDeadline && deleteButton.exists {
                RunLoop.current.run(until: Date().addingTimeInterval(0.25))
            }
        }
        XCTAssertFalse(deleteButton.exists, "删除后编辑面板未关闭")

        tapTab("首页")
        waitForExpenseLabel("本月支出 ¥0.00")
        attachScreenshot("删除账单后-首页归零")

        app.terminate()
        app = launch(reset: false)
        waitForExpenseLabel("本月支出 ¥0.00")
    }

    // MARK: 3. 重置示例数据 → 首页金额非 0 → 一键清空 → 首页归零 → 重启仍为空白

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

    // MARK: 4. 四个主页面真实点击切换，不闪退

    func testMainTabsSwitchWithoutCrash() {
        app = launch(reset: true)
        waitForExpenseLabel("本月支出 ¥0.00")

        for title in ["账单", "统计", "我的", "首页"] {
            tapTab(title)
            XCTAssertTrue(app.state == .runningForeground, "切换到 \(title) 后 App 不在前台")
        }
        XCTAssertTrue(element("home.monthExpense").waitForExistence(timeout: 5), "回到首页失败")
    }

    // MARK: 5. 一句话记账：点示例 → 确认入账 → 重启仍保留

    func testQuickAddWithExampleThenPersists() {
        app = launch(reset: true, route: "quick")

        let field = element("quick.field")
        XCTAssertTrue(field.waitForExistence(timeout: 20), "一句话记账面板没有打开")
        let example = element("quick.example.0")
        XCTAssertTrue(example.waitForExistence(timeout: 5), "找不到示例短句")
        example.tap()

        let previewAmount = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "25.00")).firstMatch
        XCTAssertTrue(previewAmount.waitForExistence(timeout: 8), "一句话记账未解析出 25.00 预览")
        attachScreenshot("一句话记账-解析预览")

        let confirm = element("quick.confirm")
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "找不到确认记账按钮")
        if !confirm.isHittable { scrollToHittable(confirm) }
        confirm.tap()

        waitForExpenseLabel("本月支出 ¥25.00")
        attachScreenshot("一句话记账-入账后")

        app.terminate()
        app = launch(reset: false)
        waitForExpenseLabel("本月支出 ¥25.00")
    }

    // MARK: 6. 记一笔 777.77 → 全局搜索金额 → 唯一结果

    func testSearchCreatedExpenseByAmount() {
        app = launch(reset: true)
        waitForExpenseLabel("本月支出 ¥0.00")
        addExpense(keys: ["7", "7", "7", ".", "7", "7"], expected: "本月支出 ¥777.77")

        app.terminate()
        app = launch(reset: false, route: "search")

        let field = element("search.field")
        XCTAssertTrue(field.waitForExistence(timeout: 20), "标签与搜索面板没有打开")
        field.tap()
        field.typeText("777.77")

        let summary = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "净支出 ¥777.77")).firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 10), "搜索结果没有显示净支出 ¥777.77")
        XCTAssertTrue(summary.label.contains("1 笔"), "搜索结果应只有 1 笔，实际：\(summary.label)")
        attachScreenshot("搜索777.77-唯一结果")
    }

    // MARK: 7. 预算：编辑总预算 → 保存 → 重启仍保留

    func testEditTotalBudgetThenPersists() {
        app = launch(reset: true, route: "budgetview")

        let edit = element("budget.editTotal")
        XCTAssertTrue(edit.waitForExistence(timeout: 20), "预算页面没有打开")
        edit.tap()

        let alert = app.alerts["月度总预算"]
        XCTAssertTrue(alert.waitForExistence(timeout: 6), "未弹出总预算编辑框")
        let field = alert.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 4), "预算输入框不存在")
        field.tap()
        let existing = (field.value as? String) ?? ""
        if existing == "金额（元）" || existing.isEmpty {
            field.typeText("2500")
        } else {
            // 默认预算为 2000，先清空旧值再输入 2500，避免拼成 20002500
            let deletes = String(repeating: XCUIKeyboardKey.delete.rawValue, count: existing.count + 2)
            field.typeText(deletes + "2500")
        }
        alert.buttons["保存"].tap()

        let budgetText = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@ OR label CONTAINS %@", "2,500", "2500")).firstMatch
        XCTAssertTrue(budgetText.waitForExistence(timeout: 8), "保存后页面未显示 2500 预算")
        attachScreenshot("预算-设为2500")

        app.terminate()
        app = launch(reset: false, route: "budgetview")
        XCTAssertTrue(element("budget.editTotal").waitForExistence(timeout: 20), "重启后预算页面没有打开")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@ OR label CONTAINS %@", "2,500", "2500")).firstMatch.waitForExistence(timeout: 8),
                      "重启后预算 2500 没有保留")
    }

    // MARK: 8. 分类管理：新增自定义分类 → 重启仍保留

    func testAddCategoryThenPersists() {
        app = launch(reset: true)
        waitForExpenseLabel("本月支出 ¥0.00")

        tapTab("我的")
        let categoriesLink = element("profile.categories")
        scrollToHittable(categoriesLink)
        categoriesLink.tap()

        let addButton = element("categories.add")
        XCTAssertTrue(addButton.waitForExistence(timeout: 10), "分类管理页没有打开")
        addButton.tap()

        let nameField = element("category.name")
        XCTAssertTrue(nameField.waitForExistence(timeout: 8), "添加分类面板没有打开")
        nameField.tap()
        nameField.typeText("CoffeeTest\n")

        let save = element("category.save")
        XCTAssertTrue(save.waitForExistence(timeout: 5), "找不到保存分类按钮")
        if !save.isHittable { scrollToHittable(save) }
        save.tap()

        XCTAssertTrue(labelContaining("CoffeeTest").waitForExistence(timeout: 10), "新增分类 CoffeeTest 未出现在列表")
        attachScreenshot("新增分类-CoffeeTest")

        app.terminate()
        app = launch(reset: false)
        waitForExpenseLabel("本月支出 ¥0.00")
        tapTab("我的")
        let categoriesLink2 = element("profile.categories")
        scrollToHittable(categoriesLink2)
        categoriesLink2.tap()
        XCTAssertTrue(labelContaining("CoffeeTest").waitForExistence(timeout: 10), "重启后新增分类丢失")
    }

    // MARK: 9. 导入备份：非法内容被拒绝且不崩溃、不破坏现有账本

    func testImportBackupRejectsInvalidContent() {
        app = launch(reset: true)
        waitForExpenseLabel("本月支出 ¥0.00")

        tapTab("我的")
        let importButton = element("profile.importBackup")
        scrollToHittable(importButton)
        importButton.tap()

        let editor = element("backup.import.text")
        XCTAssertTrue(editor.waitForExistence(timeout: 10), "导入备份面板没有打开")
        editor.tap()
        editor.typeText("not-a-valid-backup")

        let submit = element("backup.import.submit")
        XCTAssertTrue(submit.waitForExistence(timeout: 5), "找不到从粘贴内容导入按钮")
        if !submit.isHittable { scrollToHittable(submit) }
        submit.tap()

        XCTAssertTrue(element("backup.import.error").waitForExistence(timeout: 10), "非法备份没有显示错误提示")
        XCTAssertTrue(editor.exists, "非法备份不应关闭导入面板")
        XCTAssertTrue(app.state == .runningForeground, "导入非法备份后 App 不在前台")
        attachScreenshot("导入备份-非法内容被拒绝")
    }

    // MARK: 10. 无障碍：降低透明度开关真实切换并持久化

    func testReduceTransparencyTogglePersists() {
        app = launch(reset: true, route: "performance5")

        let toggle = element("perf.a11y.reduceTransparency")
        XCTAssertTrue(toggle.waitForExistence(timeout: 20), "性能与体验页面没有打开")
        let before = (toggle.value as? String) ?? ""
        XCTAssertEqual(before, "0", "降低透明度默认应关闭，实际：\(before)")

        switchToggle(toggle, to: "1")
        attachScreenshot("无障碍-降低透明度已开启")

        app.terminate()
        app = launch(reset: false, route: "performance5")
        let toggle2 = element("perf.a11y.reduceTransparency")
        XCTAssertTrue(toggle2.waitForExistence(timeout: 20), "重启后性能与体验页面没有打开")
        XCTAssertEqual((toggle2.value as? String) ?? "", "1", "重启后降低透明度开关状态丢失")
        // 恢复默认关闭，避免影响后续视觉与截图用例
        switchToggle(toggle2, to: "0")
    }

    // MARK: - v7.3 扩面 16 条：数据健康 / 极限压测 / 粗细字体 / 13 个业务中心 / 英文切换

    // MARK: 11. 数据健康一键修复 + 10 万笔极限压测

    func testV73PerformanceHealthRepairAnd100kStress() {
        app = launch(reset: true, route: "performance5")
        XCTAssertTrue(labelContaining("性能与体验").waitForExistence(timeout: 20), "性能与体验页未打开")

        let repair = element("perf.health.repair")
        XCTAssertTrue(repair.waitForExistence(timeout: 10), "找不到一键体检并修复按钮")
        if !repair.isHittable { scrollToHittable(repair) }
        repair.tap()

        let message = element("perf.health.message")
        XCTAssertTrue(message.waitForExistence(timeout: 15), "体检修复没有返回结果")
        XCTAssertTrue(message.label.contains("修复") || message.label.contains("没有可修复"), "意外结果：\(message.label)")
        attachScreenshot("v7.3-数据健康体检修复")

        let stress = element("perf.stress100k")
        XCTAssertTrue(stress.waitForExistence(timeout: 10), "找不到 10 万笔压测按钮")
        if !stress.isHittable { scrollToHittable(stress) }
        stress.tap()

        let result = element("perf.stress100k.result")
        XCTAssertTrue(result.waitForExistence(timeout: 35), "10 万笔压测没有返回结果")
        XCTAssertTrue(result.label.contains("100,000"), "压测结果未包含 100,000：\(result.label)")
        XCTAssertTrue(app.state == .runningForeground, "压测后 App 不在前台")
    }

    // MARK: 12. 粗体文字开关真实切换并跨重启持久化

    func testV73BoldTextTogglePersists() {
        app = launch(reset: true, route: "performance5")
        let toggle = element("perf.a11y.boldText")
        XCTAssertTrue(toggle.waitForExistence(timeout: 20), "性能与体验页未打开")
        XCTAssertEqual((toggle.value as? String) ?? "", "0", "粗体文字默认应关闭")
        switchToggle(toggle, to: "1")
        attachScreenshot("v7.3-粗体文字已开启")

        app.terminate()
        app = launch(reset: false, route: "performance5")
        let toggle2 = element("perf.a11y.boldText")
        XCTAssertTrue(toggle2.waitForExistence(timeout: 20), "重启后性能页未打开")
        XCTAssertEqual((toggle2.value as? String) ?? "", "1", "重启后粗体文字开关状态丢失")
        // 清理现场，避免影响后续用例
        switchToggle(toggle2, to: "0")
    }

    // MARK: 13-25. 业务中心深链页可达性（OCR / 自然语言 / 同步 / 旅行 / 订阅 / 债务 / 家庭 / 主题 / 隐私 / 故事 / 课堂 / 备份 / 数据安全）

    func testV73ScanImportCenterOpens() {
        app = launch(reset: true, route: "scan")
        XCTAssertTrue(labelContaining("智能导入").waitForExistence(timeout: 20), "截图 OCR 智能导入页未打开")
        XCTAssertTrue(labelContaining("选择账单文件").exists || labelContaining("智能导入").exists)
        attachScreenshot("v7.3-智能导入")
    }

    func testV73SmartEntryCenterOpens() {
        app = launch(reset: true, route: "say")
        XCTAssertTrue(labelContaining("一句话记账 2.0").waitForExistence(timeout: 20), "自然语言记账页未打开")
        attachScreenshot("v7.3-一句话记账")
    }

    func testV73WebDAVSyncCenterOpens() {
        app = launch(reset: true, route: "webdav")
        XCTAssertTrue(labelContaining("加密多端同步").waitForExistence(timeout: 20), "WebDAV 同步页未打开")
        XCTAssertTrue(labelContaining("WebDAV").exists, "同步页缺少 WebDAV 配置入口")
        attachScreenshot("v7.3-加密多端同步")
    }

    func testV73TravelCenterOpens() {
        app = launch(reset: true, route: "travel")
        XCTAssertTrue(labelContaining("旅行 · 外币模式").waitForExistence(timeout: 20), "旅行外币页未打开")
        attachScreenshot("v7.3-旅行外币")
    }

    func testV73SubscriptionRadarOpens() {
        app = launch(reset: true, route: "radar7")
        XCTAssertTrue(labelContaining("订阅雷达 2.0").waitForExistence(timeout: 20), "订阅雷达页未打开")
        attachScreenshot("v7.3-订阅雷达")
    }

    func testV73DebtStrategyOpens() {
        app = launch(reset: true, route: "debt5")
        XCTAssertTrue(labelContaining("债务策略 2.0").waitForExistence(timeout: 20), "债务策略页未打开")
        attachScreenshot("v7.3-债务策略")
    }

    func testV73FamilyPlusOpens() {
        app = launch(reset: true, route: "familyplus")
        XCTAssertTrue(labelContaining("家庭共享 2.0").waitForExistence(timeout: 20), "家庭共享页未打开")
        attachScreenshot("v7.3-家庭共享")
    }

    func testV73ThemeMotionOpens() {
        app = launch(reset: true, route: "themes2")
        XCTAssertTrue(labelContaining("主题与动效 2.0").waitForExistence(timeout: 20), "主题与动效页未打开")
        attachScreenshot("v7.3-主题与动效")
    }

    func testV73PrivacyVaultOpens() {
        app = launch(reset: true, route: "vault7")
        XCTAssertTrue(labelContaining("隐私保险箱 2.0").waitForExistence(timeout: 20), "隐私保险箱页未打开")
        attachScreenshot("v7.3-隐私保险箱")
    }

    func testV73AnnualStoryOpens() {
        app = launch(reset: true, route: "story7")
        XCTAssertTrue(labelContaining("年度消费故事").waitForExistence(timeout: 20), "年度消费故事页未打开")
        attachScreenshot("v7.3-年度消费故事")
    }

    func testV73FinanceClassOpens() {
        app = launch(reset: true, route: "class7")
        XCTAssertTrue(labelContaining("财务小课堂 2.0").waitForExistence(timeout: 20), "财务小课堂页未打开")
        attachScreenshot("v7.3-财务小课堂")
    }

    func testV73BackupCenterOpens() {
        app = launch(reset: true, route: "backupcenter")
        XCTAssertTrue(labelContaining("备份体检 2.0").waitForExistence(timeout: 20), "备份中心页未打开")
        attachScreenshot("v7.3-备份体检")
    }

    func testV73DataSafetyCenterOpens() {
        app = launch(reset: true, route: "security4")
        XCTAssertTrue(labelContaining("数据安全 4.0").waitForExistence(timeout: 20), "数据安全中心页未打开")
        attachScreenshot("v7.3-数据安全")
    }

    // MARK: 26. 英文环境：底部页签使用英文文案

    func testV73EnglishLanguageTabLabels() {
        app = launch(reset: true, language: "en")
        XCTAssertTrue(tabButton("Home").waitForExistence(timeout: 20), "英文模式下找不到 Home 页签")
        XCTAssertTrue(tabButton("Me").exists, "英文模式下找不到 Me 页签")
        XCTAssertTrue(tabButton("Bills").exists, "英文模式下找不到 Bills 页签")
        attachScreenshot("v7.3-英文首页")
    }

    // MARK: 27. v7.4 体验与质量中心入口

    func testV74StudioOpens() {
        app = launch(reset: true, route: "v74")
        XCTAssertTrue(labelContaining("体验与质量中心").waitForExistence(timeout: 20), "体验与质量中心未打开")
        let renewalEntry = app.buttons["v74.entry.renewal"]
        let renewalText = app.staticTexts["续签管家 2.0"]
        XCTAssertTrue(renewalEntry.waitForExistence(timeout: 10) || renewalText.exists, "续签管家入口未渲染")
        attachScreenshot("v7.4-体验与质量中心")
    }
}