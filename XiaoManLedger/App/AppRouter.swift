import SwiftUI
import Observation

// MARK: - 导航模型

enum AppTab: Hashable {
    case home, bills, add, stats, me
}

/// 全局二级页面路由（统一由 NavigationStack 的 navigationDestination 解析）
enum AppRoute: Hashable {
    case assets
    case budget
    case categories
    case recurring
    case goals
    case hub
    case themes
    case mascot
    case achievements
    case personality
    case challenge
    case reimbursement
    case installmentCalc
    case consumptionMap
    case yearVideo
    case transfer
    case cashflow
    case budgetV2
    case interactiveReport
    case mergeCenter
    case investment
    case syncCenter
    // v3.6
    case netWorth
    case investmentTrades
    case rulesCenter
    case familyCenter
    case dataMigration
    case budgetPlan
    case reportStudio
    case whaleShop
    case queryCenter
    // v3.8
    case smartEntryV38
    case reminderCenterV38
    case reportV38
    case backupCenterV38
    case account(String)
}

/// UI 级弹层路由：任何页面都能“唤起记一笔 / 一句话记账 / 编辑某笔流水”，不必层层传闭包
@MainActor
@Observable
final class UIRouter {
    var showAddSheet = false
    var showQuickSheet = false
    var editingDraft: TxDraft?
    var spotlightTxId: String?

    func presentAdd(type: TxType = .expense, amountText: String = "") {
        if amountText.isEmpty {
            editingDraft = nil
        } else {
            var d = TxDraft.new(type: type, date: Date())
            d.amountText = amountText
            editingDraft = d
        }
        showAddSheet = true
    }

    /// 处理小组件 / 控制中心按钮留下的“记一笔”请求
    func consumeQuickAddRequest() {
        guard let text = QuickAddBridge.consumeAmountText() else { return }
        presentAdd(amountText: text)
    }

    func presentEdit(_ tx: Tx, accounts: [LedgerAccount]) {
        editingDraft = TxDraft.editing(tx, accounts: accounts)
        showAddSheet = true
    }

    func presentQuick() {
        showQuickSheet = true
    }
}

struct RouteDestinations: ViewModifier {
    func body(content: Content) -> some View {
        content.navigationDestination(for: AppRoute.self) { route in
            switch route {
            case .assets: AssetsView()
            case .budget: BudgetView()
            case .categories: CategoriesView()
            case .recurring: RecurringView()
            case .goals: GoalsView()
            case .hub: LedgerHubView()
            case .themes: ThemeShopView()
            case .mascot: MascotView()
            case .achievements: AchievementsView()
            case .personality: PersonalityView()
            case .challenge: ChallengeView()
            case .reimbursement: ReimbursementView()
            case .installmentCalc: InstallmentCalcView()
            case .consumptionMap: ConsumptionMapView()
            case .yearVideo: YearReviewVideoView()
            case .transfer: LocalTransferView()
            case .cashflow: CashflowCalendarView()
            case .budgetV2: BudgetV2View()
            case .interactiveReport: InteractiveReportView()
            case .mergeCenter: MergeCenterView()
            case .investment: InvestmentView()
            case .syncCenter: SyncCenterView()
            case .netWorth: NetWorthView()
            case .investmentTrades: InvestmentTradesView()
            case .rulesCenter: RulesCenterView()
            case .familyCenter: FamilyCenterView()
            case .dataMigration: DataMigrationView()
            case .budgetPlan: BudgetPlanView()
            case .reportStudio: ReportStudioView()
            case .whaleShop: WhaleShopView()
            case .queryCenter: QueryCenterView()
            case .smartEntryV38: SmartEntryV38View()
            case .reminderCenterV38: ReminderCenterV38View()
            case .reportV38: ReportV38View()
            case .backupCenterV38: BackupCenterV38View()
            case .account(let id): AccountDetailView(accountId: id)
            }
        }
    }
}

extension View {
    /// 给 NavigationStack 的根视图挂上全部二级页面
    func appRoutes() -> some View { modifier(RouteDestinations()) }

    /// iOS 26：滚动时底部悬浮 Tab Bar 自动收起（Liquid Glass 新特性）；低版本无操作
    @ViewBuilder
    func xmTabBarMinimize() -> some View {
        if #available(iOS 26.0, *) {
            self.tabBarMinimizeBehavior(.onScrollDown)
        } else {
            self
        }
    }

    /// 统一的页面底板
    func xmPageBackground() -> some View {
        background { AuroraBackground() }
    }
}