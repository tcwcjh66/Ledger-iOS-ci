import SwiftUI

// MARK: - v3.4 现金流日历：未来 30 天账单 + 今天可以放心花多少

struct CashflowCalendarView: View {
    @Environment(LedgerStore.self) private var store
    @State private var horizon = 30
    @State private var tick = Date()

    private var events: [CashflowEvent] {
        CashflowEngine.events(recurring: store.recurring, installments: store.installments, now: tick, days: horizon)
    }

    private var safe: SafeToSpend {
        let ym = DateKey.currentYM(now: tick)
        let st = store.monthStats(ym)
        let monthEvents = CashflowEngine.events(recurring: store.recurring, installments: store.installments, now: tick, days: max(0, DateKey.daysLeft(in: ym, now: tick) - 1))
        let upcoming = CashflowEngine.upcomingTotal(monthEvents, ym: ym)
        return CashflowEngine.safeToSpend(budget: store.settings.totalBudget, spent: st.expense, upcoming: upcoming, now: tick)
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("现金流日历")
                    safeCard
                    horizonPicker
                    if events.isEmpty {
                        EmptyStateView(icon: "🗓️", title: "未来 \(horizon) 天没有计划支出",
                                       message: "把房租、话费、会员加进周期记账，或添加分期计划，这里会自动排出未来账单日历。")
                            .padding(.top, 8)
                    } else {
                        calendarList
                    }
                    tipCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { tick = Date() }
    }

    private var safeCard: some View {
        let s = safe
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("今天可以放心花").font(XMFont.rounded(14, weight: .semibold)).foregroundStyle(.white.opacity(0.92))
                Spacer()
                FunPill(text: "剩余 \(s.daysLeft) 天", emoji: "⏳", index: 0)
            }
            RollingNumberText(value: s.perDay, font: XMFont.amount(42, weight: .heavy), color: .white)
                .minimumScaleFactor(0.6).lineLimit(1)
                .accessibilityLabel("今天可以放心花 \(Money.symbol(s.perDay))")
            Text(s.isOver ? "已超支 \(Money.symbol(-s.available))：本月预算扣除计划支出后不够啦，后面几天收着点" : "= （月预算 − 已花 − 本月剩余计划支出）÷ 剩余天数")
                .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white.opacity(0.94)).lineSpacing(2)
            HStack(spacing: 8) {
                miniStat("月预算", Money.symbol(s.monthlyBudget))
                miniStat("本月已花", Money.symbol(s.spent))
                miniStat("计划支出", Money.symbol(s.upcoming))
                miniStat("还可用", Money.symbol(s.available))
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(XMColor.heroGradient, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.6), lineWidth: 1))
        .shadow(color: XMColor.blue.opacity(0.22), radius: 16, y: 8)
    }

    private func miniStat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.white.opacity(0.82)).lineLimit(1).minimumScaleFactor(0.7)
            Text(value).font(XMFont.amount(13, weight: .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.55)
        }
        .padding(.horizontal, 8).padding(.vertical, 7).frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
    }

    private var horizonPicker: some View {
        GlassSegmented(options: [(14, "未来 14 天"), (30, "未来 30 天"), (60, "未来 60 天")], selection: $horizon)
    }

    private var calendarList: some View {
        let groups = CashflowEngine.groupedByDate(events)
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "未来 \(horizon) 天账单日历", trailingText: "共 \(events.count) 笔 · 预计 \(Money.symbol(CashflowEngine.upcomingTotal(events)))")
            ForEach(groups, id: \.date) { group in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        let isToday = group.date == DateKey.todayKey(now: tick)
                        Text((isToday ? "今天 · " : "") + "\(DateKey.dayLabel(group.date)) \(DateKey.weekdayShort(group.date))")
                            .font(XMFont.rounded(13.5, weight: .heavy)).foregroundStyle(isToday ? XMColor.blue : XMColor.textSecondary)
                        Spacer()
                        Text("−" + Money.symbol(CashflowEngine.upcomingTotal(group.events)))
                            .font(XMFont.amount(12.5, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                    }
                    .padding(.horizontal, 6)
                    VStack(spacing: 0) {
                        ForEach(Array(group.events.enumerated()), id: \.element.id) { pair in
                            let e = pair.element
                            HStack(spacing: 12) {
                                Text(e.icon).font(.system(size: 19))
                                    .frame(width: 40, height: 40)
                                    .background((e.kind == .installment ? XMColor.lilac : XMColor.sky).opacity(0.22), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(e.title).font(XMFont.rounded(15, weight: .semibold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                                    Text(e.kind.title + (e.isIncome ? " · 收入" : "")).font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                                }
                                Spacer(minLength: 4)
                                Text((e.isIncome ? "+" : "−") + Money.symbol(e.amount))
                                    .font(XMFont.amount(15, weight: .bold)).foregroundStyle(e.isIncome ? XMColor.green : XMColor.textPrimary)
                            }
                            .padding(.vertical, 9)
                            .accessibilityElement(children: .combine)
                            if pair.offset < group.events.count - 1 { Divider().overlay(XMColor.separator) }
                        }
                    }
                    .padding(.horizontal, 14).padding(.vertical, 4)
                    .glassCard(radius: 22)
                }
            }
        }
    }

    private var tipCard: some View {
        HStack(alignment: .top, spacing: 10) {
            Text("🐳").font(.system(size: 22))
            Text("「今天可以放心花」已经把周期账单（房租、话费、会员）和未还分期都算进去了；临时多花一笔，它会实时变少。计划支出只统计本月剩余日期，不影响其他月份。")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(3)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
    }
}