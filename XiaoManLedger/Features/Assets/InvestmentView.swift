import SwiftUI
import Foundation

// MARK: - v3.5 投资资产：基金 / 股票 / 定期存款 / 其他（手动更新价格，离线估值）

struct InvestmentView: View {
    @Environment(LedgerStore.self) private var store
    @State private var showNew = false
    @State private var editing: InvestmentHolding?
    @State private var tick = Date()
    @State private var showQuoteImport = false

    private var summary: InvestmentSummary { store.investmentSummary(now: tick) }
    private var portfolio: PortfolioSummary { store.portfolioSummary(now: tick) }
    private var allocations: [InvestmentAllocation] { InvestmentEngine.allocation(store.investments, now: tick) }
    private var holdings: [InvestmentHolding] {
        store.investments.sorted { InvestmentEngine.marketValue($0, now: tick) > InvestmentEngine.marketValue($1, now: tick) }
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("投资资产") {
                        GlassIconButton(systemImage: "plus", size: 38) { showNew = true }
                            .accessibilityLabel("添加投资持仓")
                    }
                    heroCard
                    tradesLinkCard
                    quoteImportCard
                    if !holdings.isEmpty { allocationCard }
                    holdingsSection
                    tipCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showNew) { InvestmentEditorSheet(editing: nil) }
        .sheet(item: $editing) { h in InvestmentEditorSheet(editing: h) }
        .sheet(isPresented: $showQuoteImport) { QuoteImportSheet().environment(store) }
        .onAppear { tick = Date() }
    }

    private var heroCard: some View {
        let s = summary
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("投资总市值").font(XMFont.rounded(14, weight: .semibold)).foregroundStyle(.white.opacity(0.92))
                Spacer()
                FunPill(text: "\(s.count) 笔持仓", emoji: "📈", index: 1)
            }
            RollingNumberText(value: s.marketValue, font: XMFont.amount(40, weight: .heavy), color: .white)
                .minimumScaleFactor(0.6).lineLimit(1)
                .accessibilityLabel("投资总市值 \(Money.symbol(s.marketValue))")
            HStack(spacing: 6) {
                Image(systemName: s.profit >= 0 ? "arrow.up.right.circle.fill" : "arrow.down.right.circle.fill")
                    .font(.system(size: 14, weight: .bold))
                Text("浮动盈亏 \(Money.symbol(s.profit, showsPlus: true)) · \(String(format: "%+.2f%%", s.profitRate * 100))")
                    .font(.system(size: 13, weight: .bold))
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(.white)
            Text(s.count == 0 ? "把基金、股票、定期存款记进来，净值、收益与资产配置一屏看清" : "= 当前估值 − 持仓成本；定期存款按实际持有天数计单利，到期后不再增长")
                .font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.92)).lineSpacing(2)
            HStack(spacing: 8) {
                miniStat("持仓成本", Money.symbol(s.cost))
                miniStat("当前估值", Money.symbol(s.marketValue))
                miniStat("浮动盈亏", Money.symbol(s.profit, showsPlus: true))
                miniStat("收益率", String(format: "%+.2f%%", s.profitRate * 100))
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

    private var tradesLinkCard: some View {
        let p = portfolio
        return NavigationLink(value: AppRoute.investmentTrades) {
            HStack(spacing: 12) {
                MascotOrb(emoji: "🧾", size: 42, gradientIndex: 3)
                VStack(alignment: .leading, spacing: 3) {
                    Text("投资交易流水 · 已实现收益")
                        .font(XMFont.rounded(15, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    Text(p.tradeCount == 0 ? "记录买入、卖出、分红与手续费，算出真实总回报" : "共 \(p.tradeCount) 笔 · 已实现净收益 \(Money.symbol(p.realizedNet)) · 累计总回报 \(Money.symbol(p.totalProfit, showsPlus: true))")
                        .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textTertiary)
            }
            .padding(12).glassCard(radius: 22, interactive: true)
        }.buttonStyle(.plain)
    }

    private var quoteImportCard: some View {
        Button { showQuoteImport = true; Haptics.tap() } label: {
            HStack(spacing: 12) {
                MascotOrb(emoji: "📡", size: 42, gradientIndex: 1)
                VStack(alignment: .leading, spacing: 3) {
                    Text("批量更新行情 2.0")
                        .font(XMFont.rounded(15, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    Text("粘贴「代码=价格」一次更新全部持仓 · 支持外币持仓自动折算人民币")
                        .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(2)
                }
                Spacer(minLength: 4)
                Image(systemName: "square.and.arrow.down").font(.system(size: 15, weight: .bold)).foregroundStyle(XMColor.blue)
            }
            .padding(12).glassCard(radius: 22, interactive: true)
        }.buttonStyle(.plain)
    }

    private var allocationCard: some View {
        let total = max(0.01, summary.marketValue)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("🧩").font(.system(size: 18))
                Text("资产配置").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Text("按当前估值").font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textTertiary)
            }
            ForEach(allocations) { slice in
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text(slice.kind.icon).font(.system(size: 16))
                        Text(slice.kind.title).font(XMFont.rounded(14, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                        Spacer()
                        Text("\(Money.symbol(slice.value)) · \(String(format: "%.1f%%", slice.ratio * 100))")
                            .font(XMFont.amount(12.5, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(XMColor.track)
                            Capsule().fill(Color(xmHex: slice.colorHex))
                                .frame(width: max(6, geo.size.width * CGFloat(slice.value / total)))
                        }
                    }
                    .frame(height: 8)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private var holdingsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "我的持仓", trailingText: holdings.isEmpty ? "点右上角 ＋ 添加" : "共 \(holdings.count) 笔")
            if holdings.isEmpty {
                EmptyStateView(icon: "📈", title: "还没有投资持仓",
                               message: "点右上角 ＋ 添加基金、股票或定期存款；价格与净值手动更新，数据只存在本机，也可以随云同步一起备份。",
                               actionTitle: "添加第一笔持仓", action: { showNew = true })
            } else {
                ForEach(holdings) { h in holdingRow(h) }
            }
        }
    }

    private func holdingRow(_ h: InvestmentHolding) -> some View {
        let value = InvestmentEngine.marketValue(h, now: tick)
        let profit = InvestmentEngine.profit(h, now: tick)
        let rate = InvestmentEngine.profitRate(h, now: tick)
        let cost = InvestmentEngine.cost(h)
        return Button {
            editing = h
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    Text(h.kind.icon).font(.system(size: 21))
                        .frame(width: 44, height: 44)
                        .background(Color(xmHex: h.kind.tintHex).opacity(0.22), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(h.name).font(XMFont.rounded(15.5, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                        Text(subtitle(h, cost: cost)).font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(Money.symbol(value)).font(XMFont.amount(15.5, weight: .heavy)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                        Text("\(Money.symbol(profit, showsPlus: true)) · \(String(format: "%+.2f%%", rate * 100))")
                            .font(XMFont.amount(11.5, weight: .bold))
                            .foregroundStyle(profit >= 0 ? XMColor.green : XMColor.red)
                            .lineLimit(1)
                    }
                }
                if h.kind == .deposit {
                    let p = InvestmentEngine.depositProgress(h, now: tick)
                    VStack(alignment: .leading, spacing: 4) {
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(XMColor.track)
                                Capsule().fill(Color(xmHex: h.kind.tintHex))
                                    .frame(width: max(6, geo.size.width * CGFloat(min(max(p.ratio, 0), 1))))
                            }
                        }
                        .frame(height: 6)
                        Text(p.total > 0 ? "已计息 \(p.elapsed) / \(p.total) 天" + (InvestmentEngine.isMatured(h, now: tick) ? " · 已到期" : " · 年化 \(String(format: "%.2f", h.annualRate))%") : "填写起息日与存期后可按天估算利息")
                            .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textTertiary)
                    }
                }
            }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(radius: 24, interactive: true)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                editing = h
            } label: { Label("编辑持仓", systemImage: "pencil") }
            Button(role: .destructive) {
                store.deleteInvestment(id: h.id)
            } label: { Label("删除持仓", systemImage: "trash") }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(h.name)，\(h.kind.title)，当前估值 \(Money.symbol(value))，盈亏 \(Money.symbol(profit, showsPlus: true))")
    }

    private func subtitle(_ h: InvestmentHolding, cost: Double) -> String {
        if h.kind == .deposit {
            return "本金 \(Money.symbol(h.shares)) · 年化 \(String(format: "%.2f", h.annualRate))% · \(h.termMonths) 个月"
        }
        let codeText = h.code.isEmpty ? "" : "\(h.code) · "
        return "\(codeText)\(trimNumber(h.shares)) 份 · 成本 \(Money.symbol(cost)) · 现价 \(Money.symbol(h.currentPrice > 0 ? h.currentPrice : h.costPrice))"
    }

    private func trimNumber(_ v: Double) -> String {
        if v == v.rounded() { return String(format: "%.0f", v) }
        return String(format: "%.2f", v)
    }

    private var tipCard: some View {
        HStack(alignment: .top, spacing: 10) {
            Text("🐳").font(.system(size: 22))
            Text("Ledger 不接券商、不抓行情、不会把你的持仓发到任何服务器：基金 / 股票请在看盘后手动更新「现价」，定期存款按「本金 × 年化 ÷ 365 × 已持有天数」估算利息；数据存本机 Investments.json，并会随云同步 / 家庭共享一起合并。")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(3)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
    }
}

// MARK: - 添加 / 编辑持仓

struct InvestmentEditorSheet: View {
    @Environment(LedgerStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let editing: InvestmentHolding?

    @State private var kind: InvestmentKind
    @State private var name: String
    @State private var code: String
    @State private var sharesText: String
    @State private var costText: String
    @State private var priceText: String
    @State private var rateText: String
    @State private var termText: String
    @State private var startDate: Date
    @State private var note: String
    @State private var currency: String
    @State private var errorText: String?

    init(editing: InvestmentHolding?) {
        self.editing = editing
        let h = editing ?? InvestmentHolding(kind: .fund, startDate: DateKey.todayKey(), termMonths: 12)
        _kind = State(initialValue: h.kind)
        _name = State(initialValue: h.name)
        _code = State(initialValue: h.code)
        _sharesText = State(initialValue: h.shares > 0 ? TxDraft.text(from: h.shares) : "")
        _costText = State(initialValue: h.costPrice > 0 && h.kind != .deposit ? TxDraft.text(from: h.costPrice) : "")
        _priceText = State(initialValue: h.currentPrice > 0 && h.kind != .deposit ? TxDraft.text(from: h.currentPrice) : "")
        _rateText = State(initialValue: h.annualRate > 0 ? TxDraft.text(from: h.annualRate) : "")
        _termText = State(initialValue: String(h.termMonths > 0 ? h.termMonths : 12))
        _startDate = State(initialValue: DateKey.date(from: DateKey.isValidKey(h.startDate) ? h.startDate : DateKey.todayKey()))
        _note = State(initialValue: h.note)
        _currency = State(initialValue: h.currencyCode)
    }

    private var draftHolding: InvestmentHolding {
        InvestmentHolding(
            id: editing?.id ?? "",
            name: name,
            code: code,
            kind: kind,
            shares: Double(sharesText) ?? 0,
            costPrice: kind == .deposit ? 1 : (Double(costText) ?? 0),
            currentPrice: kind == .deposit ? 1 : (Double(priceText) ?? 0),
            annualRate: kind == .deposit ? (Double(rateText) ?? 0) : 0,
            startDate: kind == .deposit ? DateKey.key(from: startDate) : "",
            termMonths: kind == .deposit ? (Int(termText) ?? 0) : 0,
            note: note,
            updatedAt: Date(),
            currency: kind == .deposit || currency == "CNY" ? nil : currency
        )
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(editing == nil ? "添加投资持仓" : "编辑投资持仓")
                                .font(XMFont.rounded(22, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                            Text("价格手动更新 · 只存本机，可随云同步合并")
                                .font(.system(size: 12.5)).foregroundStyle(XMColor.textSecondary)
                        }
                        Spacer()
                        GlassIconButton(systemImage: "xmark", size: 36) { dismiss() }
                    }
                    .padding(.top, 6)

                    GlassSegmented(options: InvestmentKind.allCases.map { ($0, $0.title) }, selection: $kind)

                    formCard

                    if let errorText {
                        Text(errorText)
                            .font(.system(size: 13, weight: .semibold)).foregroundStyle(XMColor.red)
                            .padding(12).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 18)
                    }

                    GlassPrimaryButton(editing == nil ? "保存持仓" : "保存修改", systemImage: "checkmark.circle.fill") {
                        save()
                    }

                    if editing != nil {
                        GlassSecondaryButton("删除这笔持仓", systemImage: "trash", tint: XMColor.red) {
                            if let editing { store.deleteInvestment(id: editing.id) }
                            dismiss()
                        }
                    }
                }
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
        }
    }

    private var formCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text(kind == .deposit ? "定期存款" : kind.title)
                .font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            HubField(placeholder: kind == .deposit ? "名称，比如：三年定期" : "名称，比如：沪深300指数基金", text: $name)
            if kind != .deposit {
                HubField(placeholder: "代码（可选），比如 510300 / AAPL", text: $code)
                HStack {
                    Text("计价币种").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                    Spacer()
                    Menu {
                        ForEach(CurrencyBook.all.filter { ["CNY", "USD", "HKD", "JPY", "EUR", "GBP", "SGD", "AUD"].contains($0.code) }) { info in
                            Button { currency = info.code } label: { Text("\(info.code) · \(info.zhName)") }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Text("\(currency) · \(CurrencyBook.info(currency).zhName)").font(.system(size: 13, weight: .bold)).foregroundStyle(XMColor.blue)
                            Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                        }
                        .padding(.horizontal, 10).padding(.vertical, 6).background(XMColor.blue.opacity(0.10), in: Capsule())
                    }
                }
                HubField(placeholder: "持有份额 / 数量", text: $sharesText, keyboard: .decimalPad)
                HubField(placeholder: currency == "CNY" ? "成本单价（元）" : "成本单价（\(currency)）", text: $costText, keyboard: .decimalPad)
                HubField(placeholder: currency == "CNY" ? "当前单价（元，留空则按成本价）" : "当前单价（\(currency)，留空则按成本价）", text: $priceText, keyboard: .decimalPad)
            } else {
                HubField(placeholder: "本金（元）", text: $sharesText, keyboard: .decimalPad)
                VStack(alignment: .leading, spacing: 5) {
                    Text("年化利率（%）").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                    HubField(placeholder: "比如 2.35", text: $rateText, keyboard: .decimalPad)
                }
                VStack(alignment: .leading, spacing: 5) {
                    Text("存期（月）").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                    HubField(placeholder: "比如 12 / 36", text: $termText, keyboard: .numberPad)
                }
                HStack {
                    Text("起息日").font(.system(size: 14, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                    Spacer()
                    DatePicker("", selection: $startDate, displayedComponents: .date)
                        .labelsHidden()
                        .datePickerStyle(.compact)
                }
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.7), lineWidth: 0.8))
            }
            HubField(placeholder: "备注（可选），比如：每月定投 / 养老钱", text: $note)

            Divider().overlay(XMColor.separator)

            let cost = InvestmentEngine.cost(draftHolding, rateOverrides: store.fxOverrides)
            let value = InvestmentEngine.marketValue(draftHolding, now: Date(), rateOverrides: store.fxOverrides)
            let profit = InvestmentEngine.profit(draftHolding, now: Date(), rateOverrides: store.fxOverrides)
            VStack(alignment: .leading, spacing: 4) {
                Text("实时预览").font(.system(size: 11.5, weight: .bold)).foregroundStyle(XMColor.textTertiary)
                Text("成本 \(Money.symbol(cost)) → 当前估值 \(Money.symbol(value))")
                    .font(XMFont.amount(15, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Text("浮动盈亏 \(Money.symbol(profit, showsPlus: true))" + (cost > 0 ? " · \(String(format: "%+.2f%%", profit / cost * 100))" : ""))
                    .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(profit >= 0 ? XMColor.green : XMColor.red)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private func save() {
        errorText = nil
        let h = InvestmentHolding(
            id: editing?.id ?? "",
            name: name,
            code: code,
            kind: kind,
            shares: Double(sharesText) ?? 0,
            costPrice: kind == .deposit ? 1 : (Double(costText) ?? 0),
            currentPrice: kind == .deposit ? 1 : (Double(priceText) ?? 0),
            annualRate: kind == .deposit ? (Double(rateText) ?? 0) : 0,
            startDate: kind == .deposit ? DateKey.key(from: startDate) : "",
            termMonths: kind == .deposit ? (Int(termText) ?? 0) : 0,
            note: note,
            updatedAt: Date(),
            currency: kind == .deposit || currency == "CNY" ? nil : currency
        )
        if let err = store.saveInvestment(h) {
            errorText = err
            return
        }
        dismiss()
    }
}

// MARK: - v3.7 批量行情导入

struct QuoteImportSheet: View {
    @Environment(LedgerStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var result: QuoteImportResult?

    private var preview: String { QuoteCenterEngine.preview(text) }
    private var codes: [String] { store.investments.filter { $0.kind != .deposit && !$0.code.isEmpty }.map { "\($0.code) (\($0.name))" } }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("批量更新行情").font(XMFont.rounded(22, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                        Spacer()
                        GlassIconButton(systemImage: "xmark", size: 36) { dismiss() }
                    }.padding(.top, 8)
                    Text("每行一条：代码=价格，也支持「代码,价格」或「代码 价格」。基金 / 股票 / 其他持仓按代码匹配（定存不参与）；复制券商或行情页面的代码与价格即可。")
                        .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(3)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("粘贴行情").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                        TextEditor(text: $text)
                            .font(.system(size: 14, weight: .medium, design: .monospaced))
                            .foregroundStyle(XMColor.textPrimary)
                            .frame(minHeight: 150)
                            .scrollContentBackground(.hidden)
                            .padding(8)
                            .background(Color.white.opacity(0.68), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(XMColor.blue.opacity(0.16), lineWidth: 1))
                            .onChange(of: text) { _, _ in result = nil }
                    }
                    if !codes.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("我的持仓代码").font(.system(size: 11.5, weight: .bold)).foregroundStyle(XMColor.textTertiary)
                            Text(codes.joined(separator: " · ")).font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
                        }
                        .padding(11).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 18)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("识别预览").font(.system(size: 11.5, weight: .bold)).foregroundStyle(XMColor.textTertiary)
                        Text(preview).font(.system(size: 12, weight: .semibold, design: .monospaced)).foregroundStyle(XMColor.textPrimary).lineSpacing(3)
                    }
                    .padding(11).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 18)
                    if let result {
                        Text(result.report).font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(result.updated.isEmpty ? XMColor.orange : XMColor.green)
                            .padding(11).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 18)
                    }
                    GlassPrimaryButton("更新全部持仓价格", systemImage: "arrow.down.circle.fill", isEnabled: !QuoteCenterEngine.parse(text).isEmpty) {
                        result = store.applyQuoteImport(text)
                        if result?.updated.isEmpty == false { dismiss() }
                    }
                    Button("填入示例") { text = "000001=1.2345\nAAPL=189.5" }
                        .font(.system(size: 13, weight: .bold)).foregroundStyle(XMColor.blue)
                        .frame(maxWidth: .infinity)
                    Text("行情完全来自你粘贴的内容，App 不联网、不自动抓取，避免接口失效或隐私风险。")
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textTertiary).multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 20).padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
        }
    }
}
