import SwiftUI

// MARK: - 趣味中心：v3.1 新功能总入口（糖果色卡片 + 萌宠元素）

struct LedgerHubView: View {
    @Environment(LedgerStore.self) private var store
    @AppStorage("xm.language") private var langRaw: String = AppLanguage.zh.rawValue

    private var lang: String { langRaw }
    private func T(_ key: String) -> String { L10n.t(key, lang) }

    private let features: [(emoji: String, title: String, subtitle: String, dest: HubDestination)] = [
        ("🌊", "v8.0 七项大工程", "复式内核 · 全渠道 · AI 总监 · 同步 4.0 · 长期规划 · 系统融合", .v8Studio),
        ("🧩", "工程收官 7.5", "iOS 27 验收 · AI 周报 · 备份轮换 · 同步自检", .v75Studio),
        ("🧊", "体验与质量 7.4", "记一笔 2.0 · 保存筛选 · 图表 / 规则 / 导入 / 预测", .v74Studio),
        ("🔍", "对账中心 2.0", "账单去重 · 退款冲销 · 转账识别 · 缺失补录", .reconcileV7),
        ("🧠", "本地 AI 4.0", "月报解读 · 自然语言查账 · 语音多笔记账", .ai4V7),
        ("🧾", "票据档案 2.0", "发票税号查重 · 报销单 PDF · 进度核销", .invoiceV7),
        ("🔮", "12 个月预测 2.0", "现金流预测 · 压力测试 · 健康分 · FIRE", .forecastV7),
        ("📡", "订阅雷达 2.0", "隐藏订阅 · 涨价历史 · 试用到期 · 取消清单", .radarV7),
        ("🎪", "场景账本 2.0", "旅行 / 装修 / 婚礼 / 社团 / 副业 / 班级活动", .scenesV7),
        ("🕊️", "数据自由 2.0", "多平台导入 · 标准 .ledger · 快照差异恢复", .freedomV7),
        ("⌚", "Watch 与小组件 4.0", "手表离线记 · 今日可花 · 锁屏 / StandBy", .watchV7),
        ("🛡️", "零闪退 2.0", "崩溃修复向导 · 发版门禁 · 12 步冒烟", .qualityV7),
        ("🔐", "隐私保险箱 2.0", "诱饵密码 · 隐藏账本 · 脱敏水印 · 无障碍", .vaultV7),
        ("🎬", "年度消费故事 2.0", "消费人格 · 成就徽章 · 年度高光 · 分享文案", .storyV7),
        ("🎓", "财务小课堂 2.0", "每日 30 秒 · 小测验 · 连续打卡挑战", .classV7),
        ("🧾", "智能收单 4.0", "小票 / 电子发票解析 · 多商品拆行 · 优惠退款", .receiptV6),
        ("🧠", "规则引擎 4.0", "可视化编辑器 · 冲突检测 · 沙盒重算 · 别名合并", .rulesStudioV6),
        ("📅", "预算 5.0 · 现金流日历", "零基预算 · 周预算 · 信封滚存 · 90 天日历", .budgetV6),
        ("💎", "资产全景 2.0", "统一净值 · 信用卡账单 · 隐藏资产 · 提前还款", .assetV6),
        ("🧑‍🏫", "财务教练 5.0", "目标拆解 · 周报月报 · 习惯打卡 · 场景问答", .coachV6),
        ("👨‍👩‍👧‍👦", "家庭共享 3.0", "角色权限 · 预算分摊 · AA · 共享账单码", .familyV6),
        ("📱", "系统生态 4.0", "灵动岛 · 锁屏 · 控制中心 · Siri · Watch", .systemEcoV6),
        ("🎨", "主题与动效 2.0", "12 套主题 · 图标包 · 分享模板 · 节日彩蛋", .themeMotionV6),
        ("🛡️", "数据安全 4.0", "备份轮转 · 加密导出恢复 · 体检 · 日志脱敏", .dataSafetyV6),
        ("🚀", "发布与质量 3.0", "十项工程 · 发布门禁 · 验收清单 · 提审素材", .releaseV6),
        ("🤖", "AI 管家 4.0", "离线问答 · 预算规划 · 下月预测 · 省钱模拟", .aiButlerV5),
        ("📥", "账单导入 3.0", "微信 / 支付宝 / 银行流水智能解析 + 订阅识别", .statementAutoV5),
        ("🏠", "家庭共享 2.0", "贡献榜 · 角色权限 · 共同目标 · 智能分摊", .familyPlusV5),
        ("🎞️", "年度故事 5.0", "5 套主题 · 7 幕分镜 · 沉浸播放", .annualStoryV5),
        ("❄️", "债务策略 2.0", "雪球法 / 雪崩法 · 提前还款模拟", .debtStrategyV5),
        ("📤", "报表导出中心", "PDF / HTML / CSV / JSON 一键生成分享", .reportPackV5),
        ("⚡️", "性能与无障碍", "1 万笔压力测试 · 诊断日志 · 大字模式", .performanceV5),
        ("⌚️", "Watch 连接中心", "配对状态 · 快照推送 · watchOS Target", .watchLinkV5),
        ("🧾", "自动记账 2.0", "支付截图 OCR + 多笔识别 + 去重入账", .autoBookkeeping),
        ("🔐", "加密 WebDAV 同步", "坚果云 / NAS 双向同步 + 文件 App", .webdavSync),
        ("✈️", "旅行 · 外币模式", "当地货币 / 旅行预算环 / 日均可用", .travelMode),
        ("👨‍👩‍👧‍👦", "离线家庭共享", "二维码 / AirDrop / 分享码交换账本", .offlineFamilyShare),
        ("🎬", "年度大片 4.0", "动态图表 + 分类流向 + 分享海报", .annualStoryV4),
        ("🛡️", "数据安全 3.0", "体检修复 + 加密保险箱 + 自恢复", .securityV4),
        ("🚀", "发布与验收", "版本信息 / 更新日志 / 更新检查", .updateCenterV4),
        ("💬", "问问小账 · AI 3.0", "离线复盘评分 + 异常提醒 + 自然语言查账", .queryCenter),
        ("🪄", "一句话记账 2.0", "中文数字 / 多笔批量 / 入账可撤销", .smartEntryV38),
        ("🔔", "提醒中心", "7 天待办 + 账单雷达自动识别周期", .reminderCenterV38),
        ("🏆", "报告 3.0", "商户榜 / 环比同比 / 年度亮点", .reportV38),
        ("🛡️", "备份体检 2.0", "数据审计修复 / 归档校验 / 恢复演练", .backupCenterV38),
        ("☁️", "云同步与家庭账本", "iCloud 合并 + 6 位共享码", .syncCenter),
        ("📈", "投资资产", "基金、股票、定期净值与收益", .investment),
        ("🧮", "资产与负债 2.0", "净资产走势 + 信用卡体检", .netWorth),
        ("🧾", "投资交易流水", "买卖 / 分红 / 已实现收益", .investmentTrades),
        ("🧠", "自动规则 3.0", "优先级 + 沙盒试运行 + 批量撤销", .rulesCenter),
        ("👨‍👩‍👧", "家庭账本 2.0", "成员角色 + 共同目标 + AA 结算", .familyCenter),
        ("📦", "数据搬家中心", "钱迹 / 一木 / iCost CSV 导入", .dataMigration),
        ("📅", "预算 4.0", "年度季度 + 月底预测 + 每天可花", .budgetPlan),
        ("📑", "报告工作室", "PDF 月报 + 周报长图 + 报告 3.0", .reportStudio),
        ("🛍️", "鱼干商店", "小鲸鱼限定配饰换装", .whaleShop),
        ("📚", "多账本", "旅行、家庭、副业分开记", .books),
        ("🤝", "借还款 / AA", "谁欠谁一目了然", .debts),
        ("💳", "分期与订阅", "每月固定支出全掌握", .installments),
        ("🔍", "标签与搜索", "#聚餐 #报销 秒找到", .search),
        ("📊", "周报与对比", "环比、异常与预算建议", .digest),
        ("🌍", "外币记账", "13 种货币离线折算", .currency),
        ("🛟", "自动备份 & CSV", "每天自动留一份 + 备份体检 2.0", .dataTools),
        ("📸", "营销截图", "一键生成 App Store 风格长图", .marketing),
        ("⌚️", "Apple Watch", "手腕上的三秒记账", .watch),
        ("🎨", "主题皮肤", "8 套糖果色一键换装", .themes),
        ("🐳", "小鲸鱼养成", "投喂升级、换配饰、每日任务", .mascot),
        ("🏅", "成就徽章", "22 枚徽章 + 隐藏彩蛋", .achievements),
        ("🧪", "消费人格", "测测你是哪种花钱选手", .personality),
        ("⚡️", "存钱挑战", "365 天 / 52 周 / 盲盒 + 心愿单", .challenge),
        ("🧾", "报销与退款", "垫付、退款在途一笔不漏", .reimbursement),
        ("🧮", "真实利率", "IRR 算清分期真实年化", .installmentCalc),
        ("🗺️", "消费地图", "年度热力日历 + 时光回放", .consumptionMap),
        ("🎬", "年度回顾短片", "15 秒竖版大片导出分享", .yearVideo),
        ("🔐", "加密传输", "AES-256 隔空投送账本", .transfer),
        ("💰", "现金流日历", "未来 30 天账单 + 放心花多少", .cashflow),
        ("💌", "预算 2.0", "50-30-20 + 信封结余滚存", .budgetV2),
        ("📰", "互动月报", "翻页月报 + 3 套分享模板", .interactiveReport),
        ("📡", "合并账本", "附近设备 / 文件去重合并", .mergeCenter),
        ("💬", "问问小账", "自然语言查账，离线就能问", .queryCenter)
    ]

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    SubHeader("趣味中心")
                    heroCard
                    if let event = FunContent.seasonalEvent() { SeasonalBanner(event: event) }
                    bookStrip
                    DailyFactCard(compact: true)
                    languageCard
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        ForEach(Array(features.enumerated()), id: \.offset) { pair in
                            let idx = pair.offset
                            let f = pair.element
                            NavigationLink(value: f.dest) {
                                featureCard(idx: idx, emoji: f.emoji, title: T(f.title), subtitle: f.subtitle)
                            }
                            .buttonStyle(PressableGlassStyle(radius: 26))
                        }
                    }
                    funFooter
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .hubRouteDestinations()
    }

    private var heroCard: some View {
        HStack(spacing: 14) {
            MascotOrb(emoji: "🪄", size: 58, gradientIndex: 4)
            VStack(alignment: .leading, spacing: 4) {
                Text("嗨，\(store.settings.nickname)！")
                    .font(XMFont.rounded(20, weight: .heavy))
                    .foregroundStyle(.white)
                Text("记账也可以像玩游戏一样轻松，挑一个玩玩吧 ✨")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.94))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            XMColor.heroGradient,
            in: RoundedRectangle(cornerRadius: 28, style: .continuous)
        )
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.6), lineWidth: 1))
        .shadow(color: XMColor.blue.opacity(0.22), radius: 18, x: 0, y: 8)
    }

    private var bookStrip: some View {
        let book = store.activeBook
        let st = store.monthStats(DateKey.currentYM())
        return NavigationLink(value: HubDestination.books) {
            HStack(spacing: 12) {
                Text(book?.icon ?? "🏠").font(.system(size: 26))
                    .frame(width: 50, height: 50)
                    .background(XMColor.funGradients[0], in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text("当前账本 · \(book?.name ?? "日常账本")")
                        .font(XMFont.rounded(15.5, weight: .bold))
                        .foregroundStyle(XMColor.textPrimary)
                    Text("本月支出 \(Money.symbol(st.expense)) · 共 \(store.data.transactions.count) 笔 · 还有 \(max(0, store.liveBooks.count - 1)) 本可切换")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(XMColor.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textTertiary)
            }
            .padding(12)
            .glassCard(radius: 24, interactive: true)
        }
        .buttonStyle(.plain)
    }

    private var languageCard: some View {
        HStack(spacing: 12) {
            MascotOrb(emoji: "🌏", size: 38, gradientIndex: 1)
            Text(L10n.t("语言", lang))
                .font(XMFont.rounded(15, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            Spacer()
            GlassSegmented(options: [(AppLanguage.zh.rawValue, "简体中文"), (AppLanguage.en.rawValue, "English")],
                            selection: Binding(get: { langRaw }, set: { langRaw = $0 }))
                .frame(width: 190)
        }
        .padding(12)
        .glassCard(radius: 22)
    }

    private func featureCard(idx: Int, emoji: String, title: String, subtitle: String) -> some View {
        let g = XMColor.funGradients[idx % XMColor.funGradients.count]
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(emoji).font(.system(size: 26))
                    .frame(width: 48, height: 48)
                    .background(g, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.65), lineWidth: 1))
                Spacer()
                Image(systemName: "arrow.up.right.circle.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(XMColor.funColors[idx % XMColor.funColors.count].opacity(0.8))
            }
            Text(title)
                .font(XMFont.rounded(16, weight: .bold))
                .foregroundStyle(XMColor.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(subtitle)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(XMColor.textSecondary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 142, alignment: .topLeading)
        .glassCard(radius: 26)
    }

    private var funFooter: some View {
        HStack(spacing: 8) {
            Text("🎈").font(.system(size: 20))
            Text("更多好玩的正在路上：iCloud 同步、桌面养成、周报分享贴纸、节日限定主题…")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(XMColor.textSecondary)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 22)
    }
}

// MARK: - v3.6 可复用的 Hub 目的地映射（Hub 根页与 v3.6 新页面 sheet 共用）

struct HubDestinationView: View {
    let dest: HubDestination

    @ViewBuilder
    var body: some View {
        switch dest {
            case .books: BookShelfView()
            case .debts: DebtView()
            case .installments: InstallmentView()
            case .search: LedgerSearchView()
            case .digest: DigestView()
            case .currency: CurrencyView()
            case .dataTools: DataToolsView()
            case .marketing: MarketingShotsView()
            case .watch: WatchGuideView()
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
            case .syncCenter: SyncCenterView()
            case .investment: InvestmentView()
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
            case .recycleBin: RecycleBinView()
            case .autoBookkeeping: AutoBookkeepingView()
            case .statementImport: StatementImportView()
            case .webdavSync: WebDAVSyncView()
            case .travelMode: TravelModeView()
            case .offlineFamilyShare: OfflineFamilyShareView()
            case .annualStoryV4: AnnualStoryV4View()
            case .securityV4: SecurityCenterV4View()
            case .updateCenterV4: UpdateCenterV4View()
            case .aiButlerV5: AIFinanceButlerV5View()
            case .statementAutoV5: StatementAutoImportV5View()
            case .familyPlusV5: FamilyPlusV5View()
            case .annualStoryV5: AnnualStoryV5View()
            case .debtStrategyV5: DebtStrategyV5View()
            case .reportPackV5: ReportExportCenterView()
            case .performanceV5: PerformanceCenterV5View()
            case .watchLinkV5: WatchLinkCenterV5View()
            case .receiptV6: ReceiptScanV6View()
            case .rulesStudioV6: RulesStudioV6View()
            case .budgetV6: BudgetV6View()
            case .assetV6: AssetV6View()
            case .coachV6: CoachV6View()
            case .familyV6: FamilyV6View()
            case .systemEcoV6: SystemEcoV6View()
            case .themeMotionV6: ThemeMotionV6View()
            case .dataSafetyV6: DataSafetyV6View()
            case .releaseV6: ReleaseCenterV6View()
            case .reconcileV7: ReconcileViewV7()
            case .ai4V7: LocalAI4ViewV7()
            case .invoiceV7: InvoiceVaultV7View()
            case .forecastV7: ForecastV7View()
            case .radarV7: SubscriptionRadarV7View()
            case .scenesV7: SceneBooksV7View()
            case .freedomV7: DataFreedomV7View()
            case .watchV7: WatchEcoV7View()
            case .qualityV7: QualityV7View()
            case .vaultV7: PrivacyVaultV7View()
            case .storyV7: AnnualStoryV7View()
            case .classV7: FinanceClassV7View()
            case .v8Studio: V8StudioView()
            case .v75Studio: V75StudioView()
            case .v74Studio: V74StudioView()
                }
    }
}

struct HubRouteDestinations: ViewModifier {
    func body(content: Content) -> some View {
        content.navigationDestination(for: HubDestination.self) { HubDestinationView(dest: $0) }
    }
}

extension View {
    func hubRouteDestinations() -> some View { modifier(HubRouteDestinations()) }
}

enum HubDestination: Hashable {
    case books, debts, installments, search, digest, currency, dataTools, marketing, watch
    case themes, mascot, achievements, personality
    case challenge, reimbursement, installmentCalc, consumptionMap, yearVideo, transfer
    case cashflow, budgetV2, interactiveReport, mergeCenter
    case investment, syncCenter
    case netWorth, investmentTrades, rulesCenter, familyCenter, dataMigration, budgetPlan, reportStudio, whaleShop, queryCenter
    case smartEntryV38, reminderCenterV38, reportV38, backupCenterV38, recycleBin
    case autoBookkeeping, statementImport, webdavSync, travelMode, offlineFamilyShare
    case annualStoryV4, securityV4, updateCenterV4
    case aiButlerV5, statementAutoV5, familyPlusV5, annualStoryV5, debtStrategyV5, reportPackV5, performanceV5, watchLinkV5
    case receiptV6, rulesStudioV6, budgetV6, assetV6, coachV6, familyV6, systemEcoV6, themeMotionV6, dataSafetyV6, releaseV6
    case reconcileV7, ai4V7, invoiceV7, forecastV7, radarV7, scenesV7, freedomV7, watchV7, qualityV7, vaultV7, storyV7, classV7
    case v8Studio
    case v75Studio
    case v74Studio
}

extension HubDestination: Identifiable {
    var id: String { String(describing: self) }
}

/// 二级页面通用页头（返回 + 标题 + 右侧按钮）
struct HubHeader<Trailing: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    @ViewBuilder var trailing: () -> Trailing

    init(_ title: String, @ViewBuilder trailing: @escaping () -> Trailing) {
        self.title = title
        self.trailing = trailing
    }

    var body: some View {
        HStack {
            GlassIconButton(systemImage: "chevron.left", size: 38) { dismiss() }
            Spacer()
            Text(title).font(XMFont.rounded(18, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
            Spacer()
            trailing().frame(width: 38, height: 38)
        }
    }
}

extension HubHeader where Trailing == Color {
    init(_ title: String) { self.init(title) { Color.clear } }
}

/// 糖果色小按钮（新增 / 操作）
struct CandyButton: View {
    let title: String
    var emoji: String? = nil
    var index: Int = 0
    var enabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let emoji { Text(emoji).font(.system(size: 13)) }
                Text(title).font(XMFont.rounded(13, weight: .bold)).foregroundStyle(.white)
            }
            .padding(.horizontal, 14).padding(.vertical, 9)
            .background(XMColor.funGradients[abs(index) % XMColor.funGradients.count].opacity(enabled ? 1 : 0.4), in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.5), lineWidth: 0.8))
            .shadow(color: XMColor.blue.opacity(enabled ? 0.18 : 0), radius: 6, x: 0, y: 3)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

/// 统一的输入框样式
struct HubField: View {
    let placeholder: String
    @Binding var text: String
    var keyboard: UIKeyboardType = .default

    var body: some View {
        TextField(placeholder, text: $text)
            .keyboardType(keyboard)
            .font(.system(size: 15.5, weight: .medium))
            .foregroundStyle(XMColor.textPrimary)
            .padding(.horizontal, 14).padding(.vertical, 12)
            .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.7), lineWidth: 0.8))
    }
}

