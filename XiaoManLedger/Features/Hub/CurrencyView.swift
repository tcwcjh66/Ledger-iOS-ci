import SwiftUI

// MARK: - 外币记账：换算器 + 手动汇率 + 记一笔外币消费（自动折算人民币入账）

struct CurrencyView: View {
    @Environment(LedgerStore.self) private var store

    @State private var amountText = "100"
    @State private var fromCode = "USD"
    @State private var toCode = "CNY"
    @State private var overridesText = ""
    @State private var overridesLoaded = false
    @State private var targetCode = "USD"
    @State private var targetText = ""
    @State private var historyCode = "USD"

    // 记一笔外币
    @State private var spendText = ""
    @State private var spendCode = "JPY"
    @State private var spendCategory = "food"
    @State private var spendAccount = ""
    @State private var spendNote = ""

    private var amount: Double { Double(amountText) ?? 0 }
    private var converted: Double? {
        guard amount > 0 else { return nil }
        let cny = CurrencyBook.toCNY(amount, code: fromCode, overrides: store.fxOverrides)
        if toCode == "CNY" { return cny }
        return Money.round2(cny / max(0.000001, store.rateToCNY(toCode)))
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("外币记账")
                    converterCard
                    spendCard
                    ratesCard
                    fxTargetCard
                    fxHistoryCard
                    summaryCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            if !overridesLoaded {
                overridesText = store.fxOverrides.map { "\($0.key)=\($0.value)" }.sorted().joined(separator: ", ")
                overridesLoaded = true
            }
            if spendAccount.isEmpty { spendAccount = store.settings.lastAccountId ?? store.spendableAccounts.first?.id ?? "" }
        }
    }

    private var converterCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                MascotOrb(emoji: "✈️", size: 40, gradientIndex: 3)
                VStack(alignment: .leading, spacing: 1) {
                    Text("汇率换算").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    Text("离线静态汇率 · 可在下方手动调整").font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                }
                Spacer()
            }
            HubField(placeholder: "输入金额", text: $amountText, keyboard: .decimalPad)
            HStack(spacing: 10) {
                currencyPicker(selection: $fromCode, index: 0)
                Button {
                    swap(&fromCode, &toCode)
                } label: {
                    Image(systemName: "arrow.left.arrow.right").font(.system(size: 14, weight: .bold)).foregroundStyle(XMColor.blue)
                        .frame(width: 36, height: 36).background(Color.white.opacity(0.65), in: Circle())
                }.buttonStyle(.plain)
                currencyPicker(selection: $toCode, index: 2)
            }
            if let converted {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(CurrencyBook.format(amount, code: fromCode)) =")
                        .font(XMFont.rounded(14, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                    Text(CurrencyBook.format(converted, code: toCode))
                        .font(XMFont.amount(26, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
                .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                .background(XMColor.mint.opacity(0.18), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                Text("1 \(fromCode) ≈ \(String(format: "%.4f", store.rateToCNY(fromCode))) CNY")
                    .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textTertiary)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 26)
    }

    private func currencyPicker(selection: Binding<String>, index: Int) -> some View {
        Menu {
            ForEach(CurrencyBook.all) { c in
                Button("\(c.code) · \(c.zhName)") { selection.wrappedValue = c.code }
            }
        } label: {
            HStack(spacing: 4) {
                Text(CurrencyBook.info(selection.wrappedValue).symbol).font(XMFont.rounded(14, weight: .heavy))
                Text(selection.wrappedValue).font(XMFont.rounded(15, weight: .bold))
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold))
            }
            .foregroundStyle(XMColor.textPrimary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(XMColor.funGradients[index % XMColor.funGradients.count].opacity(0.45), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    private var spendCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("🧾").font(.system(size: 18))
                Text("记一笔外币消费").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
            }
            HStack(spacing: 10) {
                HubField(placeholder: "原币金额", text: $spendText, keyboard: .decimalPad)
                currencyPicker(selection: $spendCode, index: 1).frame(width: 118)
            }
            if let v = Double(spendText), v > 0 {
                let cny = CurrencyBook.toCNY(v, code: spendCode, overrides: store.fxOverrides)
                Text("≈ 折算 \(Money.symbol(cny)) 计入人民币账本")
                    .font(XMFont.rounded(13, weight: .bold)).foregroundStyle(XMColor.blue)
            }
            Text("分类").font(XMFont.rounded(13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(store.expenseCategories) { c in
                        Button {
                            spendCategory = c.id
                        } label: {
                            Text("\(c.icon) \(c.name)").font(XMFont.rounded(12.5, weight: .bold))
                                .foregroundStyle(spendCategory == c.id ? .white : XMColor.textSecondary)
                                .padding(.horizontal, 11).padding(.vertical, 7)
                                .background(spendCategory == c.id ? AnyShapeStyle(XMColor.heroGradient) : AnyShapeStyle(Color.white.opacity(0.55)), in: Capsule())
                        }.buttonStyle(.plain)
                    }
                }
            }
            Text("账户").font(XMFont.rounded(13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(store.spendableAccounts) { a in
                        Button {
                            spendAccount = a.id
                        } label: {
                            Text("\(a.icon) \(a.name)").font(XMFont.rounded(12.5, weight: .bold))
                                .foregroundStyle(spendAccount == a.id ? .white : XMColor.textSecondary)
                                .padding(.horizontal, 11).padding(.vertical, 7)
                                .background(spendAccount == a.id ? AnyShapeStyle(XMColor.funGradients[2]) : AnyShapeStyle(Color.white.opacity(0.55)), in: Capsule())
                        }.buttonStyle(.plain)
                    }
                }
            }
            HubField(placeholder: "备注（可选），比如「药妆店」", text: $spendNote)
            CandyButton(title: "记入账本", emoji: "💸", index: 0, enabled: (Double(spendText) ?? 0) > 0) {
                if let err = store.saveForeignExpense(originalAmount: Double(spendText) ?? 0, currencyCode: spendCode, categoryId: spendCategory, accountId: spendAccount, date: Date(), note: spendNote) {
                    store.showToast(err, style: .warning)
                } else {
                    spendText = ""; spendNote = ""
                }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 26)
    }

    private var ratesCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("🛠️").font(.system(size: 18))
                Text("手动调整汇率").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
            }
            Text("格式：币种=每一单位折合人民币，用逗号分隔，例如 USD=7.25, JPY=0.048。留空则恢复默认汇率。")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
            HubField(placeholder: "USD=7.25, JPY=0.048", text: $overridesText)
            HStack(spacing: 8) {
                CandyButton(title: "保存汇率", emoji: "💾", index: 1) {
                    let parsed = CurrencyBook.parseOverrides(overridesText)
                    store.setFxOverrides(parsed)
                    store.showToast(parsed.isEmpty ? "已恢复默认汇率" : "已保存 \(parsed.count) 个自定义汇率", style: .success)
                }
                CandyButton(title: "恢复默认", emoji: "↩️", index: 4) {
                    overridesText = ""; store.setFxOverrides([:])
                    store.showToast("已恢复默认汇率", style: .info)
                }
            }
            Text("默认参考：USD 7.12 · HKD 0.915 · JPY 0.047 · EUR 7.75 · GBP 9.05 · KRW 0.0052 · THB 0.21 · SGD 5.30")
                .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textTertiary)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 26)
    }

    private var fxTargetCard: some View {
        let statuses = store.fxTargetStatuses()
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("🎯").font(.system(size: 18))
                Text("汇率目标提醒").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                if !statuses.isEmpty { FunPill(text: "监控 \(statuses.count) 个", emoji: "📡", index: 1) }
            }
            Text("按「1 外币 = N 元人民币」填写目标价，当当前离线汇率 ≤ 目标价时视为达标；每次打开 App 会检查一次并提示（每天最多提醒一次）。")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
            HStack(spacing: 8) {
                currencyPicker(selection: $targetCode, index: 4).frame(width: 112)
                HubField(placeholder: "目标汇率，比如 7.00", text: $targetText, keyboard: .decimalPad)
            }
            CandyButton(title: "设置目标价", emoji: "🎯", index: 2, enabled: (Double(targetText) ?? 0) > 0) {
                guard let v = Double(targetText), v > 0 else { return }
                store.setFxTarget(code: targetCode, target: v)
                targetText = ""
                Haptics.success()
                store.showToast("已设置 \(targetCode) 目标汇率 ≤ \(String(format: "%.4f", v))", style: .success)
            }
            if statuses.isEmpty {
                Text("还没有设置汇率目标。比如计划去日本玩，可以给 JPY 设一个心理价位，到了就提醒你换汇。")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textTertiary)
            } else {
                ForEach(statuses, id: \.code) { st in
                    HStack(spacing: 10) {
                        Text(CurrencyBook.info(st.code).symbol).font(XMFont.rounded(14, weight: .heavy)).foregroundStyle(XMColor.blue)
                            .frame(width: 36, height: 36)
                            .background(XMColor.blue.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(st.code) · \(CurrencyBook.info(st.code).zhName)").font(XMFont.rounded(14, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                            Text("当前 \(String(format: "%.4f", st.current)) · 目标 ≤ \(String(format: "%.4f", st.target))")
                                .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                        }
                        Spacer(minLength: 0)
                        Text(st.hit ? "已达标 🎉" : "还差 \(String(format: "%.1f", max(0, st.gapPercent)))%")
                            .font(XMFont.rounded(11.5, weight: .heavy))
                            .foregroundStyle(st.hit ? XMColor.green : XMColor.orange)
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background((st.hit ? XMColor.green : XMColor.orange).opacity(0.14), in: Capsule())
                        Button {
                            store.removeFxTarget(code: st.code)
                            Haptics.soft()
                        } label: {
                            Image(systemName: "xmark.circle.fill").font(.system(size: 16)).foregroundStyle(XMColor.textTertiary)
                        }.buttonStyle(.plain)
                        .accessibilityLabel("删除 \(st.code) 汇率目标")
                    }
                    .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.5), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 26)
    }

    private var fxHistoryCard: some View {
        let current = store.rateToCNY(historyCode)
        let snaps = store.fxSnapshots(for: historyCode)
        let change = FXHistoryEngine.change(code: historyCode, in: snaps, current: current)
        let rateList = Array(snaps.reversed().prefix(6))
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("📈").font(.system(size: 18))
                Text("汇率历史 2.0").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                FunPill(text: "已记 \(snaps.count) 天", emoji: "🗓️", index: 2)
            }
            Text("每天打开页面时点一下「记录今天汇率」，就能看到某币种相对首次记录是涨是跌，换汇更有数。")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
            HStack(spacing: 8) {
                currencyPicker(selection: $historyCode, index: 5).frame(width: 112)
                VStack(alignment: .leading, spacing: 1) {
                    Text("当前 \(String(format: "%.4f", current))").font(XMFont.amount(14, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                    if let c = change, abs(c.delta) >= 0.00005 {
                        Text("较首次记录 \(c.delta > 0 ? "↑" : "↓") \(String(format: "%.2f%%", abs(c.percent) * 100))")
                            .font(.system(size: 11, weight: .semibold)).foregroundStyle(c.delta > 0 ? XMColor.orange : XMColor.green)
                    } else {
                        Text("暂无历史对比").font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textTertiary)
                    }
                }
                Spacer()
            }
            CandyButton(title: "记录今天汇率", emoji: "📌", index: 2, enabled: historyCode != "CNY") {
                let n = store.recordFXSnapshot(code: historyCode, rate: current)
                Haptics.success()
                store.showToast("已记录 \(historyCode) 今日汇率（共 \(n) 天）", style: .success)
            }
            if rateList.isEmpty {
                Text("还没有汇率快照，先记录第一天吧。")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textTertiary)
            } else {
                ForEach(rateList) { snap in
                    HStack {
                        Text(snap.dateKey).font(.system(size: 12, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                        Spacer()
                        Text(String(format: "1 %@ = %.4f CNY", snap.code, snap.rate))
                            .font(.system(size: 12.5, weight: .bold, design: .monospaced)).foregroundStyle(XMColor.textPrimary)
                    }
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .background(Color.white.opacity(0.52), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private var summaryCard: some View {
        let sum = store.foreignSpendSummary()
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("🌍").font(.system(size: 18))
                Text("本月外币消费").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                FunPill(text: "\(sum.count) 笔 · ≈ \(Money.symbol(sum.cny))", emoji: "🧳", index: 3)
            }
            if sum.byCurrency.isEmpty {
                Text("本月还没有外币消费，去国外玩或者海淘时可以用上～")
                    .font(.system(size: 13, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            } else {
                ForEach(Array(sum.byCurrency.enumerated()), id: \.offset) { pair in
                    let c = pair.element
                    HStack {
                        Text("\(c.code) · \(CurrencyBook.info(c.code).zhName)").font(XMFont.rounded(14, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                        Spacer()
                        Text("\(CurrencyBook.format(c.original, code: c.code)) ≈ \(Money.symbol(c.cny))")
                            .font(XMFont.amount(13.5, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                    }
                    .padding(.vertical, 3)
                }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 26)
    }
}
