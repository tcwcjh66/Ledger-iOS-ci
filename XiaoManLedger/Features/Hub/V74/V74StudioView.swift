import SwiftUI

// MARK: - v7.4 体验与质量中心（生活体验 × 质量收口）

enum V74Route: Hashable {
    case renewal, acceptance, charts, rules, importCenter, forecast, quality
}

struct V74StudioView: View {
    @Environment(LedgerStore.self) private var store
    @State private var renewal = RenewalTrackerV74.status()
    @State private var manualDone = AcceptanceEngineV74.loadManualDone()

    private var backupCount: Int { store.autoBackups().count }
    private var report: AcceptanceReportV74 {
        AcceptanceEngineV74.report(data: store.data, backupsCount: backupCount, manualDone: manualDone, appVersion: ReleaseQualityV7.version)
    }
    private var ruleCount: Int { SmartRuleStoreV74.load().count }

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("体验与质量中心")
                    heroCard
                    quickStrip
                    LazyVGrid(columns: columns, spacing: 12) {
                        NavigationLink(value: V74Route.renewal) {
                            entryCard("🛡️", "续签管家 2.0", renewalSubtitle, "v74.entry.renewal", 0)
                        }.buttonStyle(.plain)
                        NavigationLink(value: V74Route.acceptance) {
                            entryCard("📱", "真机验收中心", "\(report.passedCount)/\(report.totalCount) 项通过", "v74.entry.acceptance", 1)
                        }.buttonStyle(.plain)
                        NavigationLink(value: V74Route.charts) {
                            entryCard("📊", "可交互图表", "同比环比 · 分类排行", "v74.entry.charts", 2)
                        }.buttonStyle(.plain)
                        NavigationLink(value: V74Route.rules) {
                            entryCard("⚙️", "规则引擎 2.0", "\(ruleCount) 条规则 · 沙盒预演", "v74.entry.rules", 3)
                        }.buttonStyle(.plain)
                        NavigationLink(value: V74Route.importCenter) {
                            entryCard("📥", "导入预览 2.0", "通用 CSV 列映射 · 去重撤销", "v74.entry.import", 4)
                        }.buttonStyle(.plain)
                        NavigationLink(value: V74Route.forecast) {
                            entryCard("📅", "账单日历预测", "未来 30 / 60 天现金流", "v74.entry.forecast", 5)
                        }.buttonStyle(.plain)
                        NavigationLink(value: V74Route.quality) {
                            entryCard("🚀", "性能门禁", "启动 / 内存 / 崩溃演练 / 色盲", "v74.entry.quality", 3)
                        }.buttonStyle(.plain)
                        quickAddCard
                    }
                    noteCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(for: V74Route.self) { route in
            switch route {
            case .renewal: V74RenewalView()
            case .acceptance: V74AcceptanceView()
            case .charts: V74ChartsView()
            case .rules: V74RulesView()
            case .importCenter: V74ImportView()
            case .forecast: V74ForecastView()
            case .quality: V74QualityView()
            }
        }
        .onAppear {
            renewal = RenewalTrackerV74.status()
            manualDone = AcceptanceEngineV74.loadManualDone()
        }
    }

    private var renewalSubtitle: String {
        switch renewal.state {
        case .notRegistered: return "记录签名日期开始倒计时"
        case .expired: return "已过期，请尽快重新签名"
        case .expiringToday: return "今天到期，记得续签"
        case .dueSoon: return "还剩 \(renewal.daysLeft ?? 0) 天，准备续签"
        case .active: return "还剩 \(renewal.daysLeft ?? 0) 天"
        }
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                MascotOrb(emoji: "🧊", size: 50, gradientIndex: 0)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Ledger v\(ReleaseQualityV7.version)")
                        .font(XMFont.rounded(24, weight: .heavy))
                        .foregroundStyle(.white)
                    Text("生活体验 × 质量收口")
                        .font(XMFont.rounded(14, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.88))
                }
                Spacer()
                Text("7.4")
                    .font(XMFont.rounded(12, weight: .heavy))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Color.white.opacity(0.22), in: Capsule())
            }
            HStack(spacing: 8) {
                heroMetric("\(ReleaseQualityV7.totalAutomationTests)", "自动化测试")
                heroMetric("\(report.passedCount)/\(report.totalCount)", "验收项")
                heroMetric("\(ruleCount)", "自动规则")
            }
        }
        .padding(18)
        .heroBlue(radius: 30)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("v74.hero")
    }

    private func heroMetric(_ value: String, _ title: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(XMFont.rounded(18, weight: .heavy)).foregroundStyle(.white)
            Text(title).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.82))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(Color.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var quickStrip: some View {
        HStack(spacing: 8) {
            Image(systemName: "wand.and.stars").font(.system(size: 13, weight: .bold)).foregroundStyle(XMColor.blue)
            Text("记一笔 2.0（12+8 表达式、连续记账、智能分类）与保存筛选已直接升级到主流程")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(XMColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 20)
    }

    private func entryCard(_ emoji: String, _ title: String, _ subtitle: String, _ id: String, _ gradient: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(XMColor.funGradients[abs(gradient) % XMColor.funGradients.count])
                    .frame(width: 44, height: 44)
                Text(emoji).font(.system(size: 22))
            }
            Text(title).font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1).minimumScaleFactor(0.8)
            Text(subtitle).font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 142, alignment: .topLeading)
        .glassCard(radius: 24)
        .accessibilityIdentifier(id)
    }

    private var quickAddCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(XMColor.funGradients[4])
                    .frame(width: 44, height: 44)
                Text("🧮").font(.system(size: 22))
            }
            Text("记一笔 2.0").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
            Text("表达式 · 连续记账 · 智能记忆").font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(2)
            Text("已升级到首页记账面板").font(.system(size: 11, weight: .semibold)).foregroundStyle(XMColor.blue)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 142, alignment: .topLeading)
        .glassCard(radius: 24)
        .accessibilityIdentifier("v74.entry.quickadd")
    }

    private var noteCard: some View {
        HStack(alignment: .top, spacing: 8) {
            Text("ℹ️").font(.system(size: 14))
            Text("真机验收与 7 天续签需要连接 iPhone 后完成；App 内已完成清单、报告生成与提醒准备，真机项会如实标为待确认。")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(XMColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 20)
    }
}