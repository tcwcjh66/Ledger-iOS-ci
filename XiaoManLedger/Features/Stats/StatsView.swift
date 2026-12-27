import SwiftUI
import Charts

extension TrendPoint {
    var shortLabel: String { "\(DateKey.month(of: ym))月" }
}

struct DayPoint: Identifiable {
    let day: Int
    let amount: Double
    var id: Int { day }
}

struct StatsView: View {
    enum StatMode: String, CaseIterable {
        case expense, income
        var title: String { self == .expense ? "支出" : "收入" }
    }

    @Environment(LedgerStore.self) private var store
    @Environment(FunStore.self) private var fun
    @AppStorage(PrivacyTools.maskKey) private var privacyMask: Bool = false
    @State private var ym: String = DateKey.currentYM()
    @State private var mode: StatMode = .expense
    @State private var showReport = false
    @State private var showYearReport = false
    @State private var selectedDay: Int?

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    header
                    MonthSwitcher(ym: $ym)
                    GlassSegmented(options: StatMode.allCases.map { ($0, $0.title) }, selection: $mode)
                    donutCard
                    dailyCard
                    insightsCard
                    trendCard
                    reportButtons
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showReport) {
            MonthlyReportSheet(ym: ym)
                .environment(store)
        }
        .sheet(isPresented: $showYearReport) {
            YearlyReportSheet(year: Int(ym.prefix(4)) ?? 2026)
                .environment(store)
        }
        .onChange(of: ym) { _, _ in selectedDay = nil }
        .onAppear { fun.markViewedStats() }
    }

    private var stats: MonthStats { store.monthStats(ym) }

    private var slices: [CategorySlice] {
        mode == .expense
            ? LedgerMath.expenseSlices(stats, categories: store.categories)
            : LedgerMath.incomeSlices(stats, categories: store.categories)
    }

    private var total: Double { mode == .expense ? stats.expense : stats.income }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("统计")
                .font(XMFont.rounded(28, weight: .heavy))
                .foregroundStyle(XMColor.textPrimary)
            Spacer()
            Text(mode == .expense ? "共 \(stats.expenseCount) 笔支出" : "共 \(stats.incomeCount) 笔收入")
                .font(XMFont.rounded(14, weight: .semibold))
                .foregroundStyle(XMColor.textSecondary)
        }
    }

    // MARK: 分类环形图

    private var donutCard: some View {
        let list = slices
        return VStack(alignment: .leading, spacing: 14) {
            if list.isEmpty || total <= 0 {
                EmptyStateView(icon: "🍩", title: mode == .expense ? "本月还没有支出" : "本月还没有收入",
                               message: "记几笔之后，这里会出现分类占比环形图")
            } else {
                ZStack {
                    Chart(list) { slice in
                        SectorMark(angle: .value("金额", slice.amount), innerRadius: .ratio(0.64), angularInset: 1.6)
                            .cornerRadius(5)
                            .foregroundStyle(Color(xmHex: slice.colorHex))
                    }
                    .chartLegend(.hidden)
                    .frame(height: 208)

                    VStack(spacing: 2) {
                        Text(mode == .expense ? "总支出" : "总收入")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(XMColor.textSecondary)
                        Text(privacyMask ? PrivacyTools.maskedSymbol(0) : Money.symbol(total))
                            .font(XMFont.amount(24, weight: .heavy))
                            .foregroundStyle(XMColor.textPrimary)
                    }
                }
                .frame(maxWidth: .infinity)

                VStack(spacing: 12) {
                    ForEach(list) { slice in
                        sliceRow(slice)
                    }
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 28)
    }

    private func sliceRow(_ slice: CategorySlice) -> some View {
        let color = Color(xmHex: slice.colorHex)
        return HStack(spacing: 10) {
            CategoryIconBadge(icon: slice.icon, colorHex: slice.colorHex, size: 34)
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(slice.name)
                        .font(XMFont.rounded(15, weight: .semibold))
                        .foregroundStyle(XMColor.textPrimary)
                    Spacer()
                    Text("\(Money.symbol(slice.amount)) · \(Int((slice.ratio * 100).rounded()))%")
                        .font(XMFont.amount(14, weight: .bold))
                        .foregroundStyle(XMColor.textPrimary)
                }
                TrackBar(progress: slice.ratio, tint: color, height: 5)
            }
        }
    }

    // MARK: 每日支出柱状图

    private var dailyCard: some View {
        let byDay = stats.byDay
        let dim = DateKey.daysInMonth(ym)
        let points: [DayPoint] = (1...dim).map { day in
            let key = String(format: "%@-%02d", ym, day)
            return DayPoint(day: day, amount: byDay[key] ?? 0)
        }
        let maxDay = points.max { $0.amount < $1.amount }
        let picked = selectedDay.flatMap { d in points.first { $0.day == d } }
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("每日支出")
                    .font(XMFont.rounded(16, weight: .bold))
                    .foregroundStyle(XMColor.textPrimary)
                Spacer()
                if let picked {
                    Text("\(DateKey.month(of: ym))月\(picked.day)日 · \(Money.symbol(picked.amount))")
                        .font(XMFont.amount(12.5, weight: .bold))
                        .foregroundStyle(XMColor.blue)
                        .contentTransition(.numericText())
                } else if let maxDay, maxDay.amount > 0 {
                    Text("最高 \(DateKey.month(of: ym))月\(maxDay.day)日 \(Money.symbol(maxDay.amount))")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(XMColor.textSecondary)
                }
            }
            Chart(points) { p in
                BarMark(x: .value("日", p.day), y: .value("支出", p.amount))
                    .foregroundStyle(selectedDay == p.day ? XMColor.sky.gradient : XMColor.blue.gradient)
                    .cornerRadius(3)
                    .opacity(selectedDay == nil || selectedDay == p.day ? 1 : 0.35)
            }
            .chartXSelection(value: $selectedDay)
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .frame(height: 112)
            Text(selectedDay == nil ? "点一下柱子，看当天花了多少" : "再点空白处取消选中")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(XMColor.textTertiary)
            HStack {
                Text("1 日")
                Spacer()
                Text("\(dim) 日")
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(XMColor.textTertiary)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 28)
    }

    // MARK: 洞察

    private var insightsCard: some View {
        let forecast = LedgerMath.forecastInsight(ym: ym, data: store.data)
        let list = [forecast] + store.insights(ym)
        return VStack(alignment: .leading, spacing: 12) {
            Text("Ledger 洞察")
                .font(XMFont.rounded(16, weight: .bold))
                .foregroundStyle(XMColor.textPrimary)
            ForEach(list) { item in
                HStack(alignment: .top, spacing: 10) {
                    Text(item.icon)
                        .font(.system(size: 16))
                        .frame(width: 30, height: 30)
                        .background(XMColor.blue.opacity(0.10), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    Text(item.text)
                        .font(.system(size: 14.5))
                        .foregroundStyle(XMColor.textSecondary)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 28)
    }

    // MARK: 近 6 月趋势

    private var trendCard: some View {
        let points: [TrendPoint] = store.monthlyTrend(endYM: ym, months: 6)
            .map { TrendPoint(ym: $0.ym, expense: $0.expense, income: $0.income) }
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("近 6 个月支出趋势")
                    .font(XMFont.rounded(16, weight: .bold))
                    .foregroundStyle(XMColor.textPrimary)
                Spacer()
                if let first = points.first, let last = points.last {
                    let delta = last.expense - first.expense
                    Text(delta <= 0 ? "↓ \(Money.plain(abs(delta)))" : "↑ \(Money.plain(delta))")
                        .font(XMFont.rounded(12.5, weight: .bold))
                        .foregroundStyle(delta <= 0 ? XMColor.green : XMColor.orange)
                }
            }
            Chart(points) { p in
                AreaMark(x: .value("月份", p.shortLabel), y: .value("支出", p.expense))
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(LinearGradient(colors: [XMColor.blue.opacity(0.35), XMColor.blue.opacity(0.02)],
                                                    startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("月份", p.shortLabel), y: .value("支出", p.expense))
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(XMColor.blue)
                    .lineStyle(StrokeStyle(lineWidth: 2.6, lineCap: .round))
            }
            .chartYAxis(.hidden)
            .frame(height: 150)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 28)
    }

    private var reportButtons: some View {
        VStack(spacing: 10) {
            Button {
                showReport = true
            } label: {
                reportLabel(icon: "doc.richtext.fill", title: "生成 Ledger 月报", subtitle: "白蓝渐变长图 · 分享收获与洞察")
            }
            .buttonStyle(PressableGlassStyle())
            Button {
                showYearReport = true
            } label: {
                reportLabel(icon: "calendar.badge.clock", title: "生成 Ledger 年度账单", subtitle: "12 个月收支曲线 · 年度分类排行")
            }
            .buttonStyle(PressableGlassStyle())
        }
    }

    private func reportLabel(icon: String, title: String, subtitle: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(Circle().fill(.white.opacity(0.2)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(XMFont.rounded(17, weight: .bold))
                    .foregroundStyle(.white)
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.88))
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white.opacity(0.9))
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .heroBlue(radius: 26)
    }
}