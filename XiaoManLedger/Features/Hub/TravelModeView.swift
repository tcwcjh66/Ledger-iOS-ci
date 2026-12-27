import SwiftUI

// MARK: - 旅行 / 外币模式：一键切当地货币、旅行预算环、日均可用、归国归档

struct TravelModeView: View {
    @Environment(LedgerStore.self) private var store
    @StateObject private var manager = TravelModeManager.shared

    // 新建旅行表单
    @State private var destination = ""
    @State private var currencyCode = "JPY"
    @State private var budgetText = ""
    @State private var startDate = Date()
    @State private var hasEndDate = true
    @State private var endDate = DateKey.addDays(5, to: Date())
    @State private var note = ""
    @State private var formError: String?

    // 旅行中记一笔
    @State private var quickAmount = ""
    @State private var quickCategoryId = ""
    @State private var quickNote = ""
    @State private var quickError: String?
    @State private var showEndConfirm = false

    private var spendableAccounts: [LedgerAccount] { store.data.accounts.filter { !$0.isCredit } }
    private var expenseCategories: [LedgerCategory] { store.data.categories.filter { $0.type == .expense } }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("旅行 · 外币模式")
                    if let trip = manager.activeTrip, trip.isActive {
                        activeDashboard(trip)
                    } else {
                        startForm
                    }
                    if !manager.history.isEmpty { historyCard }
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            if quickCategoryId.isEmpty { quickCategoryId = expenseCategories.first?.id ?? "" }
        }
        .confirmationDialog("结束这趟旅行？", isPresented: $showEndConfirm) {
            Button("结束并归档", role: .destructive) {
                manager.endTrip()
                Haptics.success()
                store.showToast("旅行已归档，可以随时在下方查看统计", style: .success)
            }
            Button("继续旅行", role: .cancel) {}
        } message: {
            Text("归档后旅行中的记账入口会关闭，已经记下的账单不受影响。")
        }
    }

    // MARK: 新建旅行

    private var startForm: some View {
        VStack(alignment: .leading, spacing: 14) {
            heroBanner
            VStack(alignment: .leading, spacing: 10) {
                Text("开启一趟新旅行").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                HubField(placeholder: "目的地，如 东京 / 曼谷 / 香港", text: $destination)
                currencyPickerRow
                HubField(placeholder: "旅行总预算（人民币 ¥）", text: $budgetText, keyboard: .decimalPad)
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("出发").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
                        DatePicker("", selection: $startDate, displayedComponents: .date).labelsHidden()
                    }
                    Spacer(minLength: 0)
                    VStack(alignment: .leading, spacing: 4) {
                        Toggle("设返程", isOn: $hasEndDate).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary).tint(XMColor.blue)
                        if hasEndDate {
                            DatePicker("", selection: $endDate, in: startDate..., displayedComponents: .date).labelsHidden()
                        }
                    }
                }
                HubField(placeholder: "旅行备注（可选，如 毕业旅行）", text: $note)
                if let formError {
                    Text("⚠️ \(formError)").font(.system(size: 12, weight: .semibold)).foregroundStyle(XMColor.red)
                }
                GlassPrimaryButton("开启旅行模式", systemImage: "airplane.departure", isEnabled: !destination.trimmingCharacters(in: .whitespaces).isEmpty && (Double(budgetText) ?? 0) > 0) {
                    formError = nil
                    let budget = Double(budgetText) ?? 0
                    if let err = manager.start(destination: destination, currencyCode: currencyCode, budgetCNY: budget, startDate: startDate, endDate: hasEndDate ? endDate : nil, note: note) {
                        formError = err
                    } else {
                        Haptics.success()
                        destination = ""; budgetText = ""; note = ""
                        store.showToast("旅行模式已开启，记一笔会自动切到 \(currencyCode)", style: .success)
                        if quickCategoryId.isEmpty { quickCategoryId = expenseCategories.first?.id ?? "" }
                    }
                }
            }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
            tipCard
        }
    }

    private var heroBanner: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text("✈️").font(.system(size: 28))
                    .frame(width: 54, height: 54)
                    .background(.white.opacity(0.24), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text("去旅行，也能把账记明白").font(XMFont.rounded(19, weight: .heavy)).foregroundStyle(.white)
                    Text("自动切换当地货币 · 预算环 · 日均可用 · 出国账单单独归档")
                        .font(.system(size: 12.2, weight: .semibold)).foregroundStyle(.white.opacity(0.93))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(XMColor.heroGradient, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.6), lineWidth: 1))
        .shadow(color: XMColor.blue.opacity(0.22), radius: 16, y: 8)
    }

    private var currencyPickerRow: some View {
        Menu {
            ForEach(CurrencyBook.all) { info in
                Button {
                    currencyCode = info.code
                } label: {
                    Text("\(info.symbol) \(info.code) · \(info.zhName)（1 \(info.code) ≈ ¥\(String(format: "%.4g", CurrencyBook.rate(for: info.code, overrides: store.fxOverrides)))）")
                }
            }
        } label: {
            HStack(spacing: 8) {
                Text(CurrencyBook.info(currencyCode).symbol).font(XMFont.rounded(16, weight: .heavy)).foregroundStyle(XMColor.blue)
                VStack(alignment: .leading, spacing: 1) {
                    Text("当地货币 · \(CurrencyBook.info(currencyCode).zhName)").font(.system(size: 14, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                    Text("1 \(currencyCode) ≈ ¥\(String(format: "%.4g", CurrencyBook.rate(for: currencyCode, overrides: store.fxOverrides)))")
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textTertiary)
                }
                Spacer()
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textTertiary)
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.7), lineWidth: 0.8))
        }
        .buttonStyle(.plain)
    }

    private var tipCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("🧳").font(.system(size: 17))
                Text("旅行模式怎么用").font(XMFont.rounded(14.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            }
            tipRow("1", "开启后，本页记一笔会自动按当地货币折算成人民币入账，并打上旅行标签。")
            tipRow("2", "预算用人民币填，页面上同时显示当地货币等值，超支进度条一眼可见。")
            tipRow("3", "结束旅行后自动归档，之后可以随时翻看每趟旅程花了多少。")
            tipRow("4", "汇率使用离线表，可在「外币记账」里手动覆盖。")
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
    }

    private func tipRow(_ idx: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(idx).font(XMFont.rounded(11.5, weight: .heavy)).foregroundStyle(.white)
                .frame(width: 20, height: 20).background(XMColor.blue.opacity(0.85), in: Circle())
            Text(text).font(.system(size: 12.2, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: 旅行中

    @ViewBuilder
    private func activeDashboard(_ trip: TravelTrip) -> some View {
        let stats = TravelMath.stats(trip: trip, all: store.data.transactions, overrides: store.fxOverrides)
        tripHero(trip, stats)
        statsGrid(trip, stats)
        quickAddCard
        recentCard(trip, stats)
    }

    private func tripHero(_ trip: TravelTrip, _ stats: TravelStats) -> some View {
        let over = stats.remainingCNY < 0
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("正在旅行 · \(trip.currencyCode)").font(.system(size: 12, weight: .bold)).foregroundStyle(.white.opacity(0.86))
                    Text("✈️ \(trip.destination)").font(XMFont.rounded(25, weight: .heavy)).foregroundStyle(.white)
                        .lineLimit(1).minimumScaleFactor(0.75)
                    Text(dayRangeText(trip)).font(.system(size: 11.8, weight: .semibold)).foregroundStyle(.white.opacity(0.86))
                }
                Spacer(minLength: 0)
                Button {
                    showEndConfirm = true
                } label: {
                    Text("结束旅行")
                        .font(XMFont.rounded(12.5, weight: .bold)).foregroundStyle(.white)
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(.white.opacity(0.22), in: Capsule())
                        .overlay(Capsule().strokeBorder(.white.opacity(0.4), lineWidth: 0.8))
                }
                .buttonStyle(.plain)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("已花 \(Money.symbol(stats.spentCNY))").font(XMFont.rounded(28, weight: .heavy)).foregroundStyle(.white)
                    .minimumScaleFactor(0.7).lineLimit(1)
                Text("预算 \(Money.symbol(stats.budgetCNY)) · 约 \(CurrencyBook.format(stats.budgetInForeign, code: stats.currencyCode))")
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.24))
                    Capsule().fill(over ? XMColor.red : Color.white)
                        .frame(width: max(10, geo.size.width * CGFloat(min(1, max(0.03, stats.progress)))))
                }
            }
            .frame(height: 11)
            HStack {
                Text(over ? "已超支 \(Money.symbol(-stats.remainingCNY))" : "还剩 \(Money.symbol(stats.remainingCNY))")
                    .font(XMFont.rounded(13.5, weight: .bold)).foregroundStyle(.white)
                Spacer()
                Text("\(Int(stats.progress * 100))%").font(XMFont.rounded(13.5, weight: .heavy)).foregroundStyle(.white)
            }
            if !trip.note.isEmpty {
                Text("📝 \(trip.note)").font(.system(size: 11.8, weight: .medium)).foregroundStyle(.white.opacity(0.86))
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: over ? [Color(hex: 0xFF7A7A), Color(hex: 0xFFB199)] : [Color(hex: 0x5AB0FF), Color(hex: 0x8FD8FF)],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 28, style: .continuous)
        )
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.6), lineWidth: 1))
        .shadow(color: XMColor.blue.opacity(0.22), radius: 16, y: 8)
    }

    private func dayRangeText(_ trip: TravelTrip) -> String {
        let s = trip.startDate.formatted(.dateTime.month().day())
        if let end = trip.endDate { return "\(s) – \(end.formatted(.dateTime.month().day())) · 第 \(TravelMath.stats(trip: trip, all: store.data.transactions, overrides: store.fxOverrides).daysElapsed) 天" }
        return "\(s) 出发 · 第 \(TravelMath.stats(trip: trip, all: store.data.transactions, overrides: store.fxOverrides).daysElapsed) 天"
    }

    private func statsGrid(_ trip: TravelTrip, _ stats: TravelStats) -> some View {
        let items: [(icon: String, title: String, value: String, sub: String)] = [
            ("📅", "日均花费", Money.symbol(stats.dailyAverageCNY), "已过 \(stats.daysElapsed) 天"),
            ("💳", "剩余日均可用", stats.daysLeft > 0 ? Money.symbol(stats.dailyAllowanceCNY) : "—", stats.daysLeft > 0 ? "还剩 \(stats.daysLeft) 天" : "未设返程日期"),
            ("💱", "原币累计", CurrencyBook.format(stats.foreignSpent, code: stats.currencyCode), "1 \(stats.currencyCode) ≈ ¥\(String(format: "%.4g", CurrencyBook.rate(for: stats.currencyCode, overrides: store.fxOverrides)))"),
            ("🧾", "已记笔数", "\(stats.txCount) 笔", "标签 \(trip.tag)")
        ]
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 5) {
                        Text(item.icon).font(.system(size: 14))
                        Text(item.title).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                    }
                    Text(item.value).font(XMFont.amount(16.5, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                        .lineLimit(1).minimumScaleFactor(0.65)
                    Text(item.sub).font(.system(size: 10.5, weight: .medium)).foregroundStyle(XMColor.textTertiary).lineLimit(1)
                }
                .padding(12).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 20)
            }
        }
    }

    private var quickAddCard: some View {
        let trip = manager.activeTrip
        let code = trip?.currencyCode ?? "CNY"
        let info = CurrencyBook.info(code)
        let canSubmit = (Double(quickAmount) ?? 0) > 0 && !quickCategoryId.isEmpty
        return VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Text("⚡️").font(.system(size: 17))
                Text("记一笔旅行账").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Text("自动使用 \(info.symbol) \(code)").font(.system(size: 11, weight: .bold)).foregroundStyle(XMColor.blue)
                    .padding(.horizontal, 9).padding(.vertical, 4)
                    .background(XMColor.blue.opacity(0.10), in: Capsule())
            }
            HStack(spacing: 8) {
                Text(info.symbol).font(XMFont.rounded(20, weight: .heavy)).foregroundStyle(XMColor.blue)
                TextField("0.00", text: $quickAmount)
                    .keyboardType(.decimalPad)
                    .font(XMFont.amount(24, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                if let cny = travelConverted(quickAmount, code: code) {
                    Text("≈ \(Money.symbol(cny))").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(Color.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            ScrollView(.horizontal) {
                HStack(spacing: 7) {
                    ForEach(expenseCategories.prefix(10)) { cat in
                        let selected = cat.id == quickCategoryId
                        Button {
                            quickCategoryId = cat.id
                        } label: {
                            HStack(spacing: 4) {
                                Text(cat.icon).font(.system(size: 12))
                                Text(cat.name).font(.system(size: 12, weight: .semibold))
                            }
                            .foregroundStyle(selected ? .white : XMColor.textSecondary)
                            .padding(.horizontal, 10).padding(.vertical, 7)
                            .background(selected ? XMColor.blue : Color.white.opacity(0.55), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .scrollIndicators(.hidden)
            HubField(placeholder: "备注（可选，如 拉面 / 药妆）", text: $quickNote)
            if let quickError {
                Text("⚠️ \(quickError)").font(.system(size: 12, weight: .semibold)).foregroundStyle(XMColor.red)
            }
            GlassPrimaryButton("记一笔 \(info.symbol)\(quickAmount.isEmpty ? "0" : quickAmount)", systemImage: "plus.circle.fill", isEnabled: canSubmit) {
                quickError = nil
                guard let trip else { return }
                guard let amount = Double(quickAmount), amount > 0 else { quickError = "请输入大于 0 的金额"; return }
                guard let acc = spendableAccounts.first(where: { $0.id == store.settings.lastAccountId }) ?? spendableAccounts.first else { quickError = "请先在「账户」里添加一个可用账户"; return }
                let noteText = quickNote.trimmingCharacters(in: .whitespacesAndNewlines)
                let tagged = (noteText.isEmpty ? "旅行消费" : noteText) + " " + trip.tag
                if let err = store.saveForeignExpense(originalAmount: amount, currencyCode: trip.currencyCode, categoryId: quickCategoryId, accountId: acc.id, date: Date(), note: tagged) {
                    quickError = err
                } else {
                    Haptics.success()
                    quickAmount = ""; quickNote = ""
                }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func travelConverted(_ text: String, code: String) -> Double? {
        guard let v = Double(text), v > 0 else { return nil }
        return CurrencyBook.toCNY(v, code: code, overrides: store.fxOverrides)
    }

    private func recentCard(_ trip: TravelTrip, _ stats: TravelStats) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("🧾 这趟旅行的账单").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Text("\(stats.txCount) 笔").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
            }
            if stats.recent.isEmpty {
                Text("还没有旅行账单。用上面的「记一笔旅行账」记下第一笔，或到「外币记账」里记。")
                    .font(.system(size: 12.2, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
            } else {
                ForEach(stats.recent) { tx in
                    HStack(spacing: 10) {
                        Text(store.category(tx.categoryId ?? "")?.icon ?? "🧾").font(.system(size: 18))
                            .frame(width: 36, height: 36)
                            .background(XMColor.blue.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tx.note.replacingOccurrences(of: trip.tag, with: "").trimmingCharacters(in: .whitespaces).isEmpty ? (store.category(tx.categoryId ?? "")?.name ?? "旅行消费") : tx.note.replacingOccurrences(of: trip.tag, with: "").trimmingCharacters(in: .whitespaces))
                                .font(.system(size: 13.5, weight: .semibold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                            Text("\(DateKey.dayLabel(tx.date)) · \(store.category(tx.categoryId ?? "")?.name ?? "未分类")")
                                .font(.system(size: 11)).foregroundStyle(XMColor.textTertiary)
                        }
                        Spacer(minLength: 0)
                        VStack(alignment: .trailing, spacing: 1) {
                            if tx.isForeignCurrency, let c = tx.currency, let o = tx.originalAmount {
                                Text(CurrencyBook.format(o, code: c)).font(XMFont.amount(14, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                                Text("≈ \(Money.symbol(tx.amount))").font(.system(size: 10.5, weight: .medium)).foregroundStyle(XMColor.textTertiary)
                            } else {
                                Text("−" + Money.symbol(tx.amount)).font(XMFont.amount(14, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                            }
                        }
                    }
                    if tx.id != stats.recent.last?.id { Divider().opacity(0.25) }
                }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    // MARK: 历史旅行

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("🗂️").font(.system(size: 17))
                Text("旅行档案").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Text("\(manager.history.count) 趟").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
            }
            ForEach(manager.history) { trip in
                let st = TravelMath.stats(trip: trip, all: store.data.transactions, overrides: store.fxOverrides)
                HStack(spacing: 10) {
                    Text("🧳").font(.system(size: 18))
                        .frame(width: 36, height: 36)
                        .background(XMColor.funGradients[2], in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(trip.destination) · \(trip.currencyCode)").font(.system(size: 14, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                        Text("\(trip.startDate.formatted(.dateTime.month().day())) 出发 · 花了 \(Money.symbol(st.spentCNY)) · 原币 \(CurrencyBook.format(st.foreignSpent, code: trip.currencyCode))")
                            .font(.system(size: 11.2, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(2)
                    }
                    Spacer(minLength: 0)
                    Button {
                        manager.deleteHistory(trip.id)
                    } label: {
                        Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(XMColor.textTertiary)
                            .frame(width: 26, height: 26).background(Color.white.opacity(0.5), in: Circle())
                    }
                    .buttonStyle(.plain)
                }
                if trip.id != manager.history.last?.id { Divider().opacity(0.25) }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }
}