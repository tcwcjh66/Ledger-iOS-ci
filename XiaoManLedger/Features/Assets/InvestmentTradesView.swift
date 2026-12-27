import SwiftUI

// MARK: - v3.6 投资交易流水：买入 / 卖出 / 分红 / 费用，已实现收益

struct InvestmentTradesView: View {
    @Environment(LedgerStore.self) private var store
    @State private var showEditor = false
    @State private var editing: InvestmentTrade?
    @State private var tick = Date()

    private var summary: PortfolioSummary { store.portfolioSummary(now: tick) }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("投资交易流水") {
                        Button { editing = nil; showEditor = true } label: {
                            Text("＋ 记一笔").font(XMFont.rounded(13, weight: .bold)).foregroundStyle(.white)
                                .padding(.horizontal, 14).padding(.vertical, 9)
                                .background(XMColor.heroGradient, in: Capsule())
                        }.buttonStyle(.plain)
                    }
                    heroCard
                    if summary.tradeCount == 0 {
                        EmptyStateView(icon: "🧾", title: "还没有交易记录",
                                       message: "记下买入、卖出、分红和手续费，Ledger 会按持仓成本估算已实现收益与总回报率。",
                                       actionTitle: "添加第一笔交易") { editing = nil; showEditor = true }
                    } else {
                        VStack(spacing: 8) {
                            ForEach(store.investmentTrades) { t in
                                tradeRow(t)
                            }
                        }
                    }
                    disclaimer
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }.scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showEditor) { InvestmentTradeEditor(trade: editing) }
        .onAppear { tick = Date() }
    }

    private var heroCard: some View {
        let s = summary
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("累计总回报").font(XMFont.rounded(14, weight: .semibold)).foregroundStyle(.white.opacity(0.92))
                Spacer()
                FunPill(text: "已实现 + 浮动", emoji: "📊", index: 1)
            }
            RollingNumberText(value: abs(s.totalProfit), prefix: s.totalProfit >= 0 ? "+¥" : "−¥", font: XMFont.amount(36, weight: .heavy), color: .white)
                .minimumScaleFactor(0.6).lineLimit(1)
            Text("收益率 \(s.cost > 0 ? String(format: "%+.2f%%", s.totalReturnRate * 100) : "—") · 共 \(s.tradeCount) 笔交易")
                .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white.opacity(0.92))
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                stat("当前市值", Money.symbol(s.marketValue))
                stat("浮动盈亏", Money.symbol(s.unrealized))
                stat("已实现净收益", Money.symbol(s.realizedNet))
                stat("分红 / 手续费", "\(Money.symbol(s.dividends)) / \(Money.symbol(s.fees))")
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(XMColor.heroGradient, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.6), lineWidth: 1))
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.white.opacity(0.82))
            Text(value).font(XMFont.amount(13.5, weight: .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.65)
        }
        .padding(.horizontal, 9).padding(.vertical, 7).frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
    }

    private func tradeRow(_ t: InvestmentTrade) -> some View {
        let holding = store.investments.first { $0.id == t.holdingId }
        let color: Color = t.kind == .sell ? XMColor.red : (t.kind == .dividend ? XMColor.green : (t.kind == .fee ? XMColor.orange : XMColor.blue))
        return HStack(spacing: 10) {
            Text(t.kind.icon).font(.system(size: 20)).frame(width: 40, height: 40)
                .background(Color.white.opacity(0.62), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(t.kind.title).font(XMFont.rounded(13, weight: .bold)).foregroundStyle(color)
                    Text(holding?.name ?? (t.holdingId.isEmpty ? "账户费用" : "已删除持仓"))
                        .font(XMFont.rounded(14, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                }
                Text("\(DateKey.dayLabel(t.date))" + (t.kind.isTrade ? " · \(String(format: "%.2f", t.shares)) 份 × \(Money.symbol(t.price))" : "") + (t.note.isEmpty ? "" : " · \(t.note)"))
                    .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(1)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(Money.symbol(t.grossAmount)).font(XMFont.amount(14, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                if t.fee > 0 { Text("费 \(Money.symbol(t.fee))").font(.system(size: 10.5, weight: .medium)).foregroundStyle(XMColor.textTertiary) }
            }
            Menu {
                Button { editing = t; showEditor = true } label: { Label("编辑", systemImage: "pencil") }
                Button(role: .destructive) { store.deleteInvestmentTrade(id: t.id) } label: { Label("删除", systemImage: "trash") }
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 13, weight: .bold)).foregroundStyle(XMColor.textTertiary).frame(width: 26, height: 32)
            }
        }
        .padding(12).glassCard(radius: 22)
        .contextMenu {
            Button { editing = t; showEditor = true } label: { Label("编辑", systemImage: "pencil") }
            Button(role: .destructive) { store.deleteInvestmentTrade(id: t.id) } label: { Label("删除", systemImage: "trash") }
        }
    }

    private var disclaimer: some View {
        Text("已实现收益按持仓当前成本单价近似计算：卖出总额 − 卖出份额 × 成本单价 + 分红 − 手续费与费用。仅作个人记账参考，不构成投资建议。")
            .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textTertiary).lineSpacing(2)
            .padding(.horizontal, 4)
    }
}

struct InvestmentTradeEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(LedgerStore.self) private var store
    let trade: InvestmentTrade?

    @State private var holdingId = ""
    @State private var kind: InvestmentTradeKind = .buy
    @State private var sharesText = ""
    @State private var priceText = ""
    @State private var amountText = ""
    @State private var feeText = ""
    @State private var date = Date()
    @State private var note = ""
    @State private var errorText: String?

    private var computedGross: Double {
        if kind.isTrade {
            let s = Double(sharesText) ?? 0
            let p = Double(priceText) ?? 0
            return Money.round2(max(0, s) * max(0, p))
        }
        return Money.round2(max(0, Double(amountText) ?? 0))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AuroraBackground()
                ScrollView {
                    VStack(spacing: 12) {
                        fieldCard {
                            Text("交易类型").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                            GlassSegmented(options: InvestmentTradeKind.allCases.map { ($0, $0.title) }, selection: $kind)
                        }
                        fieldCard {
                            Text("关联持仓").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                            if store.investments.isEmpty {
                                Text("还没有持仓，先去「投资资产」添加；账户费用可以不关联持仓。")
                                    .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                            } else {
                                Picker("关联持仓", selection: $holdingId) {
                                    ForEach(store.investments) { h in Text("\(h.name)\(h.code.isEmpty ? "" : " · \(h.code)")").tag(h.id) }
                                }.pickerStyle(.menu).tint(XMColor.blue)
                            }
                        }
                        if kind.isTrade {
                            fieldCard {
                                Text("份额").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                                HubField(placeholder: "例如 100", text: $sharesText, keyboard: .decimalPad)
                                Text("成交单价").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                                HubField(placeholder: "例如 1.250", text: $priceText, keyboard: .decimalPad)
                            }
                        } else {
                            fieldCard {
                                Text(kind == .dividend ? "分红金额" : "费用金额").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                                HubField(placeholder: "0.00", text: $amountText, keyboard: .decimalPad)
                            }
                        }
                        fieldCard {
                            Text("手续费（可选）").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                            HubField(placeholder: "0.00", text: $feeText, keyboard: .decimalPad)
                            Text("交易日期").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                            DatePicker("", selection: $date, displayedComponents: .date).labelsHidden().datePickerStyle(.compact)
                            Text("备注").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                            HubField(placeholder: "例如 定投 / 分红 / 平台管理费", text: $note)
                        }
                        HStack {
                            Text("本次\(kind.isTrade ? "成交总额" : kind.title + "金额")")
                                .font(.system(size: 13, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                            Spacer()
                            Text(Money.symbol(computedGross)).font(XMFont.amount(22, weight: .heavy)).foregroundStyle(XMColor.blue)
                        }
                        .padding(14).glassCard(radius: 22)
                        if let errorText {
                            Text(errorText).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        GlassPrimaryButton(trade == nil ? "保存交易" : "保存修改", systemImage: "checkmark", tint: XMColor.blue) { save() }
                    }
                    .padding(20)
                }.scrollIndicators(.hidden)
            }
            .navigationTitle(trade == nil ? "记一笔投资交易" : "编辑交易")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
            }
        }
        .onAppear { load() }
    }

    private func fieldCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) { content() }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
    }

    private func load() {
        guard let t = trade else {
            holdingId = store.investments.first?.id ?? ""
            date = Date()
            return
        }
        holdingId = t.holdingId
        kind = t.kind
        sharesText = t.shares > 0 ? String(format: "%g", t.shares) : ""
        priceText = t.price > 0 ? String(format: "%g", t.price) : ""
        amountText = t.amount > 0 ? String(format: "%.2f", t.amount) : ""
        feeText = t.fee > 0 ? String(format: "%.2f", t.fee) : ""
        date = DateKey.date(from: t.date)
        note = t.note
    }

    private func save() {
        let shares = Double(sharesText.trimmingCharacters(in: .whitespaces)) ?? 0
        let price = Double(priceText.trimmingCharacters(in: .whitespaces)) ?? 0
        let amount = kind.isTrade ? Money.round2(shares * price) : (Double(amountText.trimmingCharacters(in: .whitespaces)) ?? 0)
        let fee = Double(feeText.trimmingCharacters(in: .whitespaces)) ?? 0
        let t = InvestmentTrade(id: trade?.id ?? "", holdingId: holdingId, kind: kind, shares: shares, price: price,
                                amount: amount, fee: fee, date: DateKey.key(from: date), note: note,
                                createdAt: trade?.createdAt ?? Date())
        if let err = store.saveInvestmentTrade(t) { errorText = err; return }
        dismiss()
    }
}
