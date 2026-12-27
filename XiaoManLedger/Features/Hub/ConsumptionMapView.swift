import SwiftUI

// MARK: - v3.3 消费地图与时间轴：年度热力日历 + 商户排行 + 按天回放消费故事

struct ConsumptionMapView: View {
    @Environment(LedgerStore.self) private var store
    @State private var selectedDay: String = DateKey.todayKey()
    @State private var isPlaying = false
    @State private var playTask: Task<Void, Never>?

    private var year: Int { Int(DateKey.todayKey().prefix(4)) ?? 2026 }

    private var yearTxs: [Tx] {
        store.data.transactions.filter { $0.type == .expense && $0.date.hasPrefix(String(year)) }
    }

    private var dayTotals: [String: Double] {
        var m: [String: Double] = [:]
        for t in yearTxs { m[t.date, default: 0] += t.amount }
        return m
    }

    private var maxDay: Double { max(1, dayTotals.values.max() ?? 1) }

    private var spendingDays: [(day: String, total: Double)] {
        dayTotals.map { ($0.key, $0.value) }.sorted { $0.day < $1.day }
    }

    private var topMerchants: [(name: String, count: Int, amount: Double)] {
        var counts: [String: Int] = [:]
        var amounts: [String: Double] = [:]
        for t in yearTxs {
            let key = t.note.isEmpty ? (store.category(t.categoryId)?.name ?? "未分类") : t.note
            counts[key, default: 0] += 1
            amounts[key, default: 0] += t.amount
        }
        return amounts.keys.map { ($0, counts[$0] ?? 0, amounts[$0] ?? 0) }.sorted { $0.2 > $1.2 }
    }

    private var yearTotal: Double { Money.round2(yearTxs.reduce(0) { $0 + $1.amount }) }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("消费地图")
                    heroCard
                    heatCard
                    if !spendingDays.isEmpty { timelineCard }
                    merchantCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onDisappear { playTask?.cancel(); isPlaying = false }
    }

    private var heroCard: some View {
        let best = spendingDays.max { $0.total < $1.total }
        let days = dayTotals.count
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                MascotOrb(emoji: "🗺️", size: 46, gradientIndex: 3)
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(year) 年消费足迹").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white.opacity(0.92))
                    RollingNumberText(value: yearTotal, prefix: "¥", font: XMFont.amount(30, weight: .heavy), color: .white)
                    Text("有支出的天数 \(days) 天 · 共 \(yearTxs.count) 笔").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.92))
                }
                Spacer(minLength: 0)
            }
            if let best {
                Text("💥 最难忘的一天：\(DateKey.dayLabel(best.day))，花了 \(Money.symbol(best.total))")
                    .font(.system(size: 12.5, weight: .bold)).foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(.white.opacity(0.18), in: Capsule())
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(XMColor.heroGradient, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.6), lineWidth: 1))
        .shadow(color: XMColor.blue.opacity(0.22), radius: 16, y: 8)
    }

    private var heatCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("年度消费热力日历").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Text("颜色越深花得越多").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 10) {
                ForEach(1...12, id: \.self) { m in
                    monthMini(m)
                }
            }
            HStack(spacing: 6) {
                Text("浅").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
                ForEach(0..<5, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 3, style: .continuous).fill(XMColor.blue.opacity(0.10 + Double(i) * 0.18)).frame(width: 14, height: 10)
                }
                Text("深").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
                Spacer()
                Text("\(dayTotals.count) / 365 天有记录").font(.system(size: 11, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private func monthMini(_ m: Int) -> some View {
        let ym = String(format: "%04d-%02d", year, m)
        let dim = DateKey.daysInMonth(ym)
        let cols = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)
        return VStack(alignment: .leading, spacing: 4) {
            Text("\(m)月").font(XMFont.rounded(11.5, weight: .heavy)).foregroundStyle(XMColor.textSecondary)
            LazyVGrid(columns: cols, spacing: 2) {
                ForEach(1...dim, id: \.self) { d in
                    let key = String(format: "%@-%02d", ym, d)
                    let v = dayTotals[key] ?? 0
                    let intensity = v > 0 ? min(1, 0.18 + v / maxDay * 0.82) : 0
                    let isSel = key == selectedDay
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(v > 0 ? XMColor.blue.opacity(intensity) : Color.white.opacity(0.55))
                        .aspectRatio(1, contentMode: .fit)
                        .overlay(RoundedRectangle(cornerRadius: 2, style: .continuous).strokeBorder(isSel ? XMColor.pink : Color.clear, lineWidth: 1.5))
                        .onTapGesture {
                            if v > 0 { selectedDay = key; Haptics.tap() }
                        }
                    .accessibilityLabel("\(m)月\(d)日\(v > 0 ? "支出" + Money.symbol(v) : "无支出")")
                }
            }
        }
        .padding(7)
        .background(selectedDay.hasPrefix(ym) ? XMColor.blue.opacity(0.08) : Color.clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var timelineCard: some View {
        let txs = store.data.transactions.filter { $0.date == selectedDay }.sorted { $0.amount > $1.amount }
        let total = dayTotals[selectedDay] ?? 0
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("消费时间轴").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    Text("\(selectedDay) · 支出 \(Money.symbol(total)) · \(txs.count) 笔").font(.system(size: 12, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                }
                Spacer()
                Button {
                    togglePlayback()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        Text(isPlaying ? "暂停" : "回放").font(.system(size: 12, weight: .heavy))
                    }
                    .foregroundStyle(.white).padding(.horizontal, 11).padding(.vertical, 7)
                    .background(XMColor.blue, in: Capsule())
                }.buttonStyle(.plain)
                .accessibilityLabel(isPlaying ? "暂停时间轴回放" : "播放时间轴回放")
            }
            if txs.isEmpty {
                Text("这一天没有支出，点热力日历里有颜色的格子看看当天的故事。").font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            } else {
                VStack(spacing: 0) {
                    ForEach(txs.prefix(12)) { tx in
                        HStack(spacing: 10) {
                            Text(store.category(tx.categoryId)?.icon ?? "✨").font(.system(size: 18))
                                .frame(width: 36, height: 36)
                                .background(XMColor.blue.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(tx.note.isEmpty ? (store.category(tx.categoryId)?.name ?? "支出") : tx.note)
                                    .font(XMFont.rounded(14, weight: .semibold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                                Text("\(store.category(tx.categoryId)?.name ?? "其他") · \(store.decoration(tx.id)?.mood ?? "💭")").font(.system(size: 11)).foregroundStyle(XMColor.textSecondary)
                            }
                            Spacer()
                            Text("−" + Money.symbol(tx.amount)).font(XMFont.amount(14.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                        }
                        .padding(.vertical, 7)
                        if tx.id != txs.prefix(12).last?.id { Divider().overlay(XMColor.separator) }
                    }
                }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private var merchantCard: some View {
        let top = Array(topMerchants.prefix(6))
        let maxAmt = max(1, top.first?.amount ?? 1)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("年度消费排行榜").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Text("按备注 / 商户汇总").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
            }
            if top.isEmpty {
                Text("今年还没有支出记录。").font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            } else {
                ForEach(Array(top.enumerated()), id: \.offset) { pair in
                    let i = pair.offset
                    let item = pair.element
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(["🥇", "🥈", "🥉", "4️⃣", "5️⃣", "6️⃣"][i % 6]).font(.system(size: 14))
                            Text(item.name).font(XMFont.rounded(13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                            Text("×\(item.count)").font(.system(size: 11, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
                            Spacer()
                            Text(Money.symbol(item.amount)).font(XMFont.amount(13.5, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                        }
                        TrackBar(progress: item.amount / maxAmt, tint: XMColor.funColors[i % XMColor.funColors.count], height: 6)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private func togglePlayback() {
        if isPlaying {
            playTask?.cancel(); isPlaying = false; return
        }
        let days = spendingDays.map { $0.day }
        guard !days.isEmpty else { return }
        isPlaying = true
        Haptics.tap()
        playTask = Task { @MainActor in
            for d in days {
                if Task.isCancelled { break }
                selectedDay = d
                Haptics.soft()
                try? await Task.sleep(nanoseconds: 650_000_000)
            }
            isPlaying = false
        }
    }
}
