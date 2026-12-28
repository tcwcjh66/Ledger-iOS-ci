import SwiftUI

/// 根容器：原生 TabView（iOS 26 自动呈现悬浮液态玻璃 Tab Bar）+ 全局弹层 + Toast + 深链路由
struct RootView: View {
    @Environment(LedgerStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @State private var router = UIRouter()
    @State private var appLock = AppLockManager()
    @State private var theme = ThemeManager.shared
    @State private var fun = FunStore.shared
    @AppStorage("xm.language") private var langRaw: String = AppLanguage.zh.rawValue
    @AppStorage(PrivacyTools.maskKey) private var privacyMask: Bool = false
    @AppStorage("xm.didOnboarding") private var didOnboarding: Bool = false
    @State private var showOnboarding = false
    @State private var showCurtain = false
    @State private var showMascotSheet = false
    @State private var showCashflowSheet = false
    @State private var showScanImport = false
    @State private var showReportStudio = false
    @State private var showRulesCenter = false
    @State private var showNetWorthSheet = false
    @State private var showBudgetPlanSheet = false
    @State private var showAskSheet = false
    @State private var showSmartEntrySheet = false
    @State private var showReminderSheet = false
    @State private var showAutoBookSheet = false
    @State private var autoBookClipboard = false
    @State private var showTravelSheet = false
    @State private var showWebDAVSheet = false
    @State private var showFamilyShareSheet = false
    @State private var showAnnualStorySheet = false
    @State private var showSecuritySheet = false
    @State private var showUpdateSheet = false
    @State private var showButlerSheet = false
    @State private var showSearchSheet = false
    @State private var showBudgetDetailSheet = false
    @State private var showPerformanceSheet = false
    @State private var v6Sheet: HubDestination?
    @State private var backgroundedAt: Date?
    @State private var tab: AppTab = .home
    @State private var lastTab: AppTab = .home

    var body: some View {
        @Bindable var router = router

        ZStack {
            TabView(selection: $tab) {
                Tab(L10n.t("首页", langRaw), systemImage: "house.fill", value: AppTab.home) {
                    NavigationStack { HomeView().appRoutes().hubRouteDestinations() }
                }
                Tab(L10n.t("账单", langRaw), systemImage: "list.bullet.rectangle.fill", value: AppTab.bills) {
                    NavigationStack { BillsView().appRoutes().hubRouteDestinations() }
                }
                Tab(L10n.t("记一笔", langRaw), systemImage: "plus.circle.fill", value: AppTab.add) {
                    Color.clear
                }
                Tab(L10n.t("统计", langRaw), systemImage: "chart.bar.xaxis", value: AppTab.stats) {
                    NavigationStack { StatsView().appRoutes().hubRouteDestinations() }
                }
                Tab(L10n.t("我的", langRaw), systemImage: "person.fill", value: AppTab.me) {
                    NavigationStack { ProfileView().appRoutes().hubRouteDestinations() }
                }
            }
            .tint(XMColor.blue)
            .id(theme.currentID)
            .xmTabBarMinimize()
            .blur(radius: appLock.isLocked ? 24 : 0)
            .onChange(of: tab) { _, newValue in
                if newValue == .add {
                    // 「记一笔」不是页面，而是一个动作：拦截选中并弹出记账面板，停留在原页签
                    router.presentAdd()
                    tab = lastTab
                } else {
                    lastTab = newValue
                }
            }

            if let celebration = fun.celebration {
                CelebrationOverlay(celebration: celebration) { id in fun.clearCelebration(id) }
                    .zIndex(20)
            }

            ToastOverlay()

            if appLock.isLocked {
                AppLockView()
                    .transition(.opacity)
                    .zIndex(10)
            }

            if privacyMask && showCurtain {
                PrivacyCurtainView()
                    .transition(.opacity)
                    .zIndex(30)
            }

            if showOnboarding {
                OnboardingView {
                    didOnboarding = true
                    withAnimation(.easeInOut(duration: 0.3)) { showOnboarding = false }
                }
                .environment(store)
                .environment(router)
                .environment(fun)
                .environment(appLock)
                .transition(.opacity)
                .zIndex(50)
            }
        }
        .environment(router)
        .environment(appLock)
        .environment(fun)
        .sheet(isPresented: $router.showAddSheet) {
            AddTransactionSheet(editingDraft: router.editingDraft)
                .environment(store)
                .environment(router)
                .environment(fun)
                .environment(appLock)
        }
        .sheet(isPresented: $router.showQuickSheet) {
            QuickAddSheet()
                .environment(store)
                .environment(router)
                .environment(fun)
                .environment(appLock)
        }
        .sheet(isPresented: $showCashflowSheet) {
            NavigationStack { CashflowCalendarView() }
                .environment(store).environment(fun).environment(router).environment(appLock)
        }
        .sheet(isPresented: $showMascotSheet) {
            NavigationStack { MascotView() }
                .environment(store)
                .environment(fun)
                .environment(router)
                .environment(appLock)
        }
        .sheet(isPresented: $showScanImport) {
            StatementImportView(autoClipboard: true)
                .environment(store)
                .environment(fun)
                .environment(router)
                .environment(appLock)
        }
        .sheet(isPresented: $showReportStudio) {
            NavigationStack { ReportStudioView() }.environment(store).environment(fun).environment(router).environment(appLock)
                .modifier(RouteDestinations()).hubRouteDestinations()
        }
        .sheet(isPresented: $showRulesCenter) {
            NavigationStack { RulesCenterView() }.environment(store).environment(fun).environment(router).environment(appLock)
                .modifier(RouteDestinations()).hubRouteDestinations()
        }
        .sheet(isPresented: $showNetWorthSheet) {
            NavigationStack { NetWorthView() }.environment(store).environment(fun).environment(router).environment(appLock)
                .modifier(RouteDestinations()).hubRouteDestinations()
        }
        .sheet(isPresented: $showBudgetPlanSheet) {
            NavigationStack { BudgetPlanView() }.environment(store).environment(fun).environment(router).environment(appLock)
                .modifier(RouteDestinations()).hubRouteDestinations()
        }
        .sheet(isPresented: $showAskSheet) {
            NavigationStack { QueryCenterView() }.environment(store).environment(fun).environment(router).environment(appLock)
                .modifier(RouteDestinations()).hubRouteDestinations()
        }
        .sheet(isPresented: $showSmartEntrySheet) {
            NavigationStack { SmartEntryV38View() }.environment(store).environment(fun).environment(router).environment(appLock)
                .modifier(RouteDestinations()).hubRouteDestinations()
        }
        .sheet(isPresented: $showReminderSheet) {
            NavigationStack { ReminderCenterV38View() }.environment(store).environment(fun).environment(router).environment(appLock)
                .modifier(RouteDestinations()).hubRouteDestinations()
        }
        .sheet(isPresented: $showAutoBookSheet) {
            NavigationStack { AutoBookkeepingView(autoClipboard: autoBookClipboard) }
                .environment(store).environment(fun).environment(router).environment(appLock)
                .modifier(RouteDestinations()).hubRouteDestinations()
        }
        .sheet(isPresented: $showTravelSheet) {
            NavigationStack { TravelModeView() }.environment(store).environment(fun).environment(router).environment(appLock)
                .modifier(RouteDestinations()).hubRouteDestinations()
        }
        .sheet(isPresented: $showWebDAVSheet) {
            NavigationStack { WebDAVSyncView() }.environment(store).environment(fun).environment(router).environment(appLock)
                .modifier(RouteDestinations()).hubRouteDestinations()
        }
        .sheet(isPresented: $showFamilyShareSheet) {
            NavigationStack { OfflineFamilyShareView() }.environment(store).environment(fun).environment(router).environment(appLock)
                .modifier(RouteDestinations()).hubRouteDestinations()
        }
        .sheet(isPresented: $showAnnualStorySheet) {
            NavigationStack { AnnualStoryV4View() }.environment(store).environment(fun).environment(router).environment(appLock)
                .modifier(RouteDestinations()).hubRouteDestinations()
        }
        .sheet(isPresented: $showSecuritySheet) {
            NavigationStack { SecurityCenterV4View() }.environment(store).environment(fun).environment(router).environment(appLock)
                .modifier(RouteDestinations()).hubRouteDestinations()
        }
        .sheet(isPresented: $showUpdateSheet) {
            NavigationStack { UpdateCenterV4View() }.environment(store).environment(fun).environment(router).environment(appLock)
                .modifier(RouteDestinations()).hubRouteDestinations()
        }
        .sheet(isPresented: $showButlerSheet) {
            NavigationStack { AIFinanceButlerV5View() }.environment(store).environment(fun).environment(router).environment(appLock)
                .modifier(RouteDestinations()).hubRouteDestinations()
        }
        .sheet(isPresented: $showSearchSheet) {
            NavigationStack { LedgerSearchView() }.environment(store).environment(fun).environment(router).environment(appLock)
                .modifier(RouteDestinations()).hubRouteDestinations()
        }
        .sheet(isPresented: $showBudgetDetailSheet) {
            NavigationStack { BudgetView() }.environment(store).environment(fun).environment(router).environment(appLock)
                .modifier(RouteDestinations()).hubRouteDestinations()
        }
        .sheet(isPresented: $showPerformanceSheet) {
            NavigationStack { PerformanceCenterV5View() }.environment(store).environment(fun).environment(router).environment(appLock)
                .modifier(RouteDestinations()).hubRouteDestinations()
        }
        .sheet(item: $v6Sheet) { dest in
            NavigationStack { HubDestinationView(dest: dest) }
                .environment(store).environment(fun).environment(router).environment(appLock)
                .modifier(RouteDestinations()).hubRouteDestinations()
        }
        .onChange(of: privacyMask) { _, on in
            if !on { showCurtain = false }
        }
        .onOpenURL { url in handle(url) }
        .onContinueUserActivity("com.apple.corespotlightitem") { activity in
            if let id = activity.userInfo?["kCSSearchableItemActivityIdentifier"] as? String, !id.isEmpty {
                if id.hasPrefix("v8:") {
                    let parts = id.split(separator: ":").map(String.init)
                    let route = parts.count > 1 ? parts[1] : "hub"
                    let focus = (route == "planning" || route == "accounting") ? route : "hub"
                    UserDefaults.standard.set(focus, forKey: "xm.v8.focus")
                    v6Sheet = .v8Studio
                } else {
                    router.spotlightTxId = id
                    tab = .bills
                }
            }
        }
        .onAppear {
            if !didOnboarding { showOnboarding = true }
            store.refreshRecurring()
            SpotlightIndexer.schedule(store: store, delay: 800_000_000)
            router.consumeQuickAddRequest()
            Task { await V8AutoSyncRunner.runIfNeeded(store: store) }
            syncSystemIfNeeded()
            if let pending = UserDefaults.standard.string(forKey: SystemEntryDelegate.pendingKey), !pending.isEmpty {
                UserDefaults.standard.removeObject(forKey: SystemEntryDelegate.pendingKey)
                if let url = URL(string: "\(LedgerShared.deepLinkScheme)://\(pending)") {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { handle(url) }
                }
            }
            #if DEBUG
            // 仅 Debug 测试包：CI 冒烟通过环境变量直接唤起指定深链，绕开系统「在 Ledger 中打开？」确认框
            if let raw = ProcessInfo.processInfo.environment["LEDGER_SMOKE_ROUTE"], let url = URL(string: raw) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { handle(url) }
            }
#endif
            _ = fun.sync(store: store)
            alertFxTargetsIfNeeded()
            WatchSyncManager.shared.start(store: store)
            WatchSyncManager.shared.push(store: store)
            Task { await CloudSyncManager.shared.syncOnForeground(store: store) }
            autoSyncWebDAVIfNeeded()
            let unclean = LaunchCrashGuard.beginLaunch()
            QualityV7Engine.beginSession(version: ReleaseQualityV7.version)
            QualityV7Engine.recordMetric(name: "launch_to_root_ms", milliseconds: Date().timeIntervalSince(AppLaunchClockV7.startedAt) * 1000)
            if unclean {
                DiagnosticsV5.record(category: "crash", message: "检测到上次异常退出，已进入启动体检")
                let report = DataSafetyGuard.audit(store.data)
                if report.fixableCount > 0 {
                    store.showToast("上次可能异常退出，体检发现 \(report.fixableCount) 处异常，可到「数据安全 3.0」一键修复", style: .warning)
                } else {
                    store.showToast("上次可能异常退出，账本体检正常 🛡️", style: .info)
                }
            }
            if store.settings.faceIDLock {
                appLock.lockIfNeeded(enabled: true)
                Task { await appLock.unlock() }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                showCurtain = false
                if store.settings.faceIDLock,
                   AutoLockPolicy.shouldLock(backgroundedAt: backgroundedAt, now: Date(), timeoutSeconds: store.settings.autoLockSeconds) {
                    appLock.lockIfNeeded(enabled: true)
                }
                backgroundedAt = nil
                store.refreshRecurring()
                router.consumeQuickAddRequest()
                Task { await V8AutoSyncRunner.runIfNeeded(store: store) }
                syncSystemIfNeeded()
                _ = fun.sync(store: store)
                alertFxTargetsIfNeeded()
                WatchSyncManager.shared.push(store: store)
                Task { await CloudSyncManager.shared.syncOnForeground(store: store) }
                autoSyncWebDAVIfNeeded()
                if store.settings.faceIDLock, appLock.isLocked, !appLock.isAuthenticating {
                    Task { await appLock.unlock() }
                }
            case .inactive:
                if privacyMask || (PrivacyVaultV7.load().enabled && PrivacyVaultV7.load().screenshotBlur) { showCurtain = true }
            case .background:
                if privacyMask || (PrivacyVaultV7.load().enabled && PrivacyVaultV7.load().screenshotBlur) { showCurtain = true }
                LaunchCrashGuard.markClean()
                QualityV7Engine.endSession()
                backgroundedAt = backgroundedAt ?? Date()
                if store.settings.faceIDLock, store.settings.autoLockSeconds <= 0 { appLock.lockIfNeeded(enabled: true) }
                if store.settings.liveActivityEnabled {
                    #if canImport(ActivityKit)
                    LedgerLiveActivityManager.sync(enabled: true, snapshot: LedgerSnapshot.make(from: store))
                    #endif
                }
            default:
                break
            }
        }
        .onChange(of: store.data) { _, _ in
            let silent = store.consumeFunCelebrationSuppression()
            _ = fun.sync(store: store, silent: silent)
            if silent { fun.celebration = nil }
            WatchSyncManager.shared.push(store: store)
            #if canImport(ActivityKit)
            if store.settings.liveActivityEnabled {
                LedgerLiveActivityManager.sync(enabled: true, snapshot: LedgerSnapshot.make(from: store))
            }
            #endif
        }
        .onChange(of: store.revision) { _, _ in
            CloudSyncManager.shared.scheduleAutoSync(store: store)
            SpotlightIndexer.schedule(store: store)
        }
    }

    /// 同步本地通知（每日提醒 / 目标到期 / 周期扣款 / 预算 90% 警告）与灵动岛实时预算
    private func syncSystemIfNeeded() {
        Task {
            await NotificationScheduler.shared.sync(store: store)
            await NotificationScheduler.shared.alertBudgetIfNeeded(store: store)
        }
        #if canImport(ActivityKit)
        LedgerLiveActivityManager.sync(enabled: store.settings.liveActivityEnabled, snapshot: LedgerSnapshot.make(from: store))
        #endif
    }

    /// 深链（小组件点击 / 快捷指令 / 通知）：xiaoman://add、xiaoman://quick、xiaoman://bills、xiaoman://stats、xiaoman://goals
    private func handle(_ url: URL) {
        guard url.scheme == LedgerShared.deepLinkScheme else { return }
        switch url.host {
        case "add":
            router.consumeQuickAddRequest()
            if !router.showAddSheet { router.presentAdd() }
        case "quick": router.presentQuick()
        case "bills": tab = .bills
        case "stats": tab = .stats
        case "me": tab = .me
        case "mascot":
            if url.query?.contains("feed=1") == true { fun.feed() }
            showMascotSheet = true
        case "cashflow": showCashflowSheet = true
        case "budget": tab = .home
        case "budgetview": showBudgetDetailSheet = true
        case "search": showSearchSheet = true
        case "performance5": showPerformanceSheet = true
        case "scan": showScanImport = true
        case "report": showReportStudio = true
        case "rules": showRulesCenter = true
        case "networth": showNetWorthSheet = true
        case "budgetplan": showBudgetPlanSheet = true
        case "ask": showAskSheet = true
        case "say":
            showSmartEntrySheet = true
            if let q = url.query?.removingPercentEncoding, !q.isEmpty {
                UserDefaults.standard.set(q, forKey: "xm.pendingSmartEntry")
            }
        case "reminders": showReminderSheet = true
        case "report3": showReportStudio = true
        case "backup": tab = .me
        case "backupcenter", "backup3": v6Sheet = .backupCenterV38
        case "debt5": v6Sheet = .debtStrategyV5
        case "familyplus": v6Sheet = .familyPlusV5
        case "autobook":
            autoBookClipboard = url.query?.contains("clipboard=1") == true
            showAutoBookSheet = true
        case "travel": showTravelSheet = true
        case "webdav": showWebDAVSheet = true
        case "familyshare": showFamilyShareSheet = true
        case "annualstory": showAnnualStorySheet = true
        case "security": showSecuritySheet = true
        case "update": showUpdateSheet = true
        case "butler": showButlerSheet = true
        case "receipt": v6Sheet = .receiptV6
        case "rules4": v6Sheet = .rulesStudioV6
        case "budget5": v6Sheet = .budgetV6
        case "assets2": v6Sheet = .assetV6
        case "coach", "coach5": v6Sheet = .coachV6
        case "family3": v6Sheet = .familyV6
        case "system4": v6Sheet = .systemEcoV6
        case "themes2": v6Sheet = .themeMotionV6
        case "security4": v6Sheet = .dataSafetyV6
        case "release3": v6Sheet = .releaseV6
        case "reconcile7": v6Sheet = .reconcileV7
        case "ai4": v6Sheet = .ai4V7
        case "invoice7": v6Sheet = .invoiceV7
        case "forecast7": v6Sheet = .forecastV7
        case "radar7", "subscriptions7": v6Sheet = .radarV7
        case "scenes7": v6Sheet = .scenesV7
        case "freedom7": v6Sheet = .freedomV7
        case "watch7": v6Sheet = .watchV7
        case "quality7": v6Sheet = .qualityV7
        case "vault7": v6Sheet = .vaultV7
        case "story7": v6Sheet = .storyV7
        case "class7": v6Sheet = .classV7
        case "v8", "v8accounting", "v8pipeline", "v8director", "v8sync", "v8planning", "v8system", "v8engineering":
            let q = url.query ?? ""
            let host = url.host ?? ""
            let focus: String
            if host == "v8accounting" || q.contains("focus=accounting") { focus = "accounting" }
            else if host == "v8pipeline" || q.contains("focus=pipeline") { focus = "pipeline" }
            else if host == "v8director" || q.contains("focus=director") { focus = "director" }
            else if host == "v8sync" || q.contains("focus=sync") { focus = "sync" }
            else if host == "v8planning" || q.contains("focus=planning") { focus = "planning" }
            else if host == "v8system" || q.contains("focus=system") { focus = "system" }
            else if host == "v8engineering" || q.contains("focus=engineering") { focus = "engineering" }
            else { focus = "hub" }
            UserDefaults.standard.set(focus, forKey: "xm.v8.focus")
            v6Sheet = .v8Studio
        case "v75", "v75coach", "v75backup", "v75sync":
            let q = url.query ?? ""
            let host = url.host ?? ""
            if q.contains("focus=coach") || host == "v75coach" { UserDefaults.standard.set("coach", forKey: "xm.v75.focus") }
            else if q.contains("focus=backup") || host == "v75backup" { UserDefaults.standard.set("backup", forKey: "xm.v75.focus") }
            else if q.contains("focus=sync") || host == "v75sync" { UserDefaults.standard.set("sync", forKey: "xm.v75.focus") }
            else { UserDefaults.standard.set("compat", forKey: "xm.v75.focus") }
            v6Sheet = .v75Studio
        case "v74", "renewal74", "acceptance74": v6Sheet = .v74Studio
        default: tab = .home
        }
    }

    /// WebDAV 开启「自动同步」时，每次打开 / 回前台静默双向同步一次
    private func autoSyncWebDAVIfNeeded() {
        let manager = WebDAVSyncManager.shared
        guard manager.config.autoSync, manager.isReady else { return }
        Task { await manager.sync(store: store, mode: .twoWay) }
    }

    /// 打开 App / 回前台时检查汇率目标是否达标，每天最多提醒一次
    private func alertFxTargetsIfNeeded() {
        let hits = store.fxTargetStatuses().filter { $0.hit }
        guard !hits.isEmpty else { return }
        let today = DateKey.todayKey()
        guard UserDefaults.standard.string(forKey: PrivacyTools.lastFxAlertDayKey) != today else { return }
        UserDefaults.standard.set(today, forKey: PrivacyTools.lastFxAlertDayKey)
        let names = hits.map { "\($0.code)（当前 \(String(format: "%.4f", $0.current)) ≤ 目标 \(String(format: "%.4f", $0.target))）" }.joined(separator: "、")
        store.showToast("💱 汇率达标：\(names)", style: .success)
        Haptics.success()
    }
}

/// 隐私遮罩：切到后台 / 应用切换器时盖住账单内容，防止多任务预览泄露金额
struct PrivacyCurtainView: View {
    var body: some View {
        ZStack {
            AuroraBackground()
            VStack(spacing: 12) {
                Text("🐳").font(.system(size: 64))
                    .frame(width: 112, height: 112)
                    .background(Color.white.opacity(0.6), in: Circle())
                    .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                HStack(spacing: 6) {
                    Image(systemName: "lock.fill").font(.system(size: 15, weight: .bold))
                    Text("Ledger 已隐身").font(XMFont.rounded(22, weight: .heavy))
                }.foregroundStyle(XMColor.textPrimary)
                Text("金额与账单已隐藏 · 回到 App 自动恢复").font(.system(size: 13, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
            }
        }
        .ignoresSafeArea()
    }
}
