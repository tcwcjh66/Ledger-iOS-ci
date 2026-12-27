import SwiftUI

// Ledger · Watch 首页：本月支出 / 预算进度环 / 净资产 / 目标 + 快捷记账入口

struct WatchHomeView: View {
    @EnvironmentObject private var model: WatchModel
    @State private var showQuickAdd = false
    @State private var showCategoryPicker = false

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                budgetRing
                whaleStrip
                statsRow
                Button {
                    showQuickAdd = true
                } label: {
                    Label("记一笔", systemImage: "plus.circle.fill")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(red: 0.24, green: 0.65, blue: 1.0))

                if model.pendingCount > 0 {
                    Text("还有 \(model.pendingCount) 笔待同步到 iPhone")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 4)
        }
        .navigationTitle("Ledger")
        .sheet(isPresented: $showQuickAdd) { WatchQuickAddView().environmentObject(model) }
    }

    private var budgetRing: some View {
        let s = model.snapshot
        let pct = s.budgetProgress
        let tint: Color = pct > 1 ? .orange : Color(red: 0.24, green: 0.65, blue: 1.0)
        return ZStack {
            Circle().stroke(tint.opacity(0.22), lineWidth: 9)
            Circle().trim(from: 0, to: CGFloat(min(1, max(0.02, pct))))
                .stroke(tint, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 1) {
                Text("\(s.monthTitle)已花").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                Text(MoneyText.short(s.monthExpense)).font(.system(size: 20, weight: .heavy, design: .rounded)).minimumScaleFactor(0.6).lineLimit(1)
                Text(s.totalBudget > 0 ? (s.budgetRemaining >= 0 ? "剩 \(MoneyText.short(s.budgetRemaining))" : "超 \(MoneyText.short(-s.budgetRemaining))") : "未设预算")
                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                    .foregroundStyle(s.budgetRemaining >= 0 ? .secondary : .orange)
            }
        }
        .frame(width: 110, height: 110)
        .padding(.top, 4)
    }

    private var whaleStrip: some View {
        let s = model.snapshot
        return HStack(spacing: 6) {
            Text("🐳").font(.system(size: 16))
            Text("Lv.\(s.mascotLevel ?? 1)").font(.system(size: 12, weight: .heavy, design: .rounded))
            Spacer(minLength: 2)
            Text("🔥\(s.streakDays ?? 0) 天").font(.system(size: 11, weight: .bold, design: .rounded)).foregroundStyle(.secondary)
            Spacer(minLength: 2)
            Text("🐟\(s.fishCount ?? 0)").font(.system(size: 11, weight: .bold, design: .rounded)).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(Color.white.opacity(0.10), in: Capsule())
    }

    private var statsRow: some View {
        let s = model.snapshot
        return HStack(spacing: 6) {
            miniStat("净资产", MoneyText.short(s.netWorth), "💰")
            miniStat("日均可用", MoneyText.short(max(0, s.dailyAvailable)), "💧")
        }
    }

    private func miniStat(_ title: String, _ value: String, _ emoji: String) -> some View {
        VStack(spacing: 2) {
            Text(emoji).font(.system(size: 14))
            Text(title).font(.system(size: 9.5, weight: .semibold)).foregroundStyle(.secondary)
            Text(value).font(.system(size: 12, weight: .heavy, design: .rounded)).lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 7)
        .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

enum MoneyText {
    static func short(_ v: Double) -> String {
        let r = (v * 100).rounded() / 100
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.numberStyle = .decimal
        f.maximumFractionDigits = abs(r) >= 10000 ? 0 : (r == r.rounded() ? 0 : 1)
        let body = f.string(from: NSNumber(value: r)) ?? String(format: "%.0f", r)
        return "¥" + body
    }
}
