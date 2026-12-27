import SwiftUI

// MARK: - 月报模型（纯数据，与视图解耦）

struct MonthlyReportModel {
    let ym: String
    let expense: Double
    let income: Double
    let balance: Double
    let count: Int
    let budgetTotal: Double
    let budgetPct: Double
    let budgetLeft: Double
    let topSlices: [CategorySlice]
    let insights: [Insight]

    @MainActor
    static func make(store: LedgerStore, ym: String) -> MonthlyReportModel {
        let st = store.monthStats(ym)
        let budget = store.settings.totalBudget
        let slices = LedgerMath.expenseSlices(st, categories: store.categories)
        return MonthlyReportModel(
            ym: ym,
            expense: st.expense,
            income: st.income,
            balance: st.balance,
            count: st.expenseCount,
            budgetTotal: budget,
            budgetPct: budget > 0 ? st.expense / budget : 0,
            budgetLeft: budget - st.expense,
            topSlices: Array(slices.prefix(5)),
            insights: Array(store.insights(ym).prefix(4))
        )
    }
}

// MARK: - 月报海报（固定 375pt 宽，ImageRenderer 以 3x 输出 1125px 长图）

struct MonthlyReportPoster: View {
    let model: MonthlyReportModel

    private let ink = Color(hex: 0x17335E)
    private let sub = Color(hex: 0x5F7699)

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            posterHeader
            heroCard
            if !model.topSlices.isEmpty { topCard }
            if !model.insights.isEmpty { insightCard }
            footer
        }
        .padding(.horizontal, 22)
        .padding(.top, 24)
        .padding(.bottom, 20)
        .frame(width: 375, alignment: .leading)
        .background {
            ZStack {
                LinearGradient(colors: [Color(hex: 0xFFFFFF), Color(hex: 0xEBF4FF), Color(hex: 0xCFE4FF)],
                               startPoint: .top, endPoint: .bottom)
                Circle().fill(Color(hex: 0x9BDCFF).opacity(0.28)).frame(width: 240, height: 240)
                    .blur(radius: 60).offset(x: 150, y: -240)
                Circle().fill(Color(hex: 0x8EC9FF).opacity(0.18)).frame(width: 260, height: 260)
                    .blur(radius: 70).offset(x: -140, y: 330)
            }
        }
        .environment(\.colorScheme, .light)
    }

    private var posterHeader: some View {
        HStack(spacing: 10) {
            LogoBadge(size: 40)
            VStack(alignment: .leading, spacing: 1) {
                Text("Ledger")
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                    .foregroundStyle(ink)
                Text("\(DateKey.monthTitle(model.ym)) · 月度报告")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(sub)
            }
        }
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(DateKey.month(of: model.ym)) 月支出 · 本月概览")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.92))
            Text(Money.symbol(model.expense))
                .font(.system(size: 42, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(.white)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .padding(.top, 8)
            HStack(spacing: 12) {
                Text("收入 \(Money.symbol(model.income))")
                Rectangle().fill(.white.opacity(0.35)).frame(width: 1, height: 12)
                Text("结余 \(Money.symbol(model.balance))")
            }
            .font(.system(size: 14, weight: .semibold, design: .rounded))
            .foregroundStyle(.white.opacity(0.95))
            .padding(.top, 6)

            if model.budgetTotal > 0 {
                ProgressBar(progress: model.budgetPct, tint: model.budgetPct > 1 ? Color(hex: 0xFFD86B) : .white, height: 8)
                    .padding(.top, 16)
                Text(budgetLine)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.9))
                    .padding(.top, 9)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .heroBlue(radius: 26)
    }

    private var budgetLine: String {
        let pct = Int(min(999, (model.budgetPct * 100).rounded()))
        if model.budgetLeft >= 0 { return "预算已用 \(pct)% · 还剩 \(Money.symbol(model.budgetLeft))" }
        return "预算已用 \(pct)% · 超支 \(Money.symbol(-model.budgetLeft))"
    }

    private var topCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("支出分类 TOP\(model.topSlices.count)")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(ink)
                Spacer()
                Text("共 \(model.count) 笔")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Color(hex: 0x8B9AB0))
            }
            ForEach(model.topSlices) { slice in
                VStack(spacing: 6) {
                    HStack(spacing: 8) {
                        Circle().fill(Color(xmHex: slice.colorHex)).frame(width: 9, height: 9)
                        Text(slice.name)
                            .font(.system(size: 14.5, weight: .semibold))
                            .foregroundStyle(ink)
                        Spacer()
                        Text("\(Money.symbol(slice.amount)) · \(Int((slice.ratio * 100).rounded()))%")
                            .font(.system(size: 13.5, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(ink)
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color(hex: 0x3EA5FF).opacity(0.08))
                            Capsule()
                                .fill(Color(xmHex: slice.colorHex))
                                .frame(width: max(4, geo.size.width * CGFloat(min(1, max(0, slice.ratio)))))
                        }
                    }
                    .frame(height: 5)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Color.white.opacity(0.9), lineWidth: 1)
        }
        .shadow(color: Color(hex: 0x3EA5FF).opacity(0.08), radius: 16, x: 0, y: 8)
    }

    private var insightCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Ledger 洞察")
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(Color(hex: 0x3EA5FF))
            ForEach(model.insights) { item in
                HStack(alignment: .top, spacing: 7) {
                    Text(item.icon).font(.system(size: 14))
                    Text(item.text)
                        .font(.system(size: 14))
                        .foregroundStyle(ink)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Color.white.opacity(0.9), lineWidth: 1)
        }
        .shadow(color: Color(hex: 0x3EA5FF).opacity(0.08), radius: 16, x: 0, y: 8)
    }

    private var footer: some View {
        Text("Ledger · 一句话记账 · 小得盈满")
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(Color(hex: 0x7C8DA6))
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.top, 4)
    }
}

// MARK: - 渲染 & 预览弹层

@MainActor
enum ReportRenderer {
    static func render(_ model: MonthlyReportModel) -> UIImage? {
        let renderer = ImageRenderer(content: MonthlyReportPoster(model: model))
        renderer.scale = 3
        renderer.isOpaque = true
        return renderer.uiImage
    }
}

struct MonthlyReportSheet: View {
    @Environment(LedgerStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let ym: String
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 16) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Ledger 月报")
                                .font(XMFont.rounded(24, weight: .heavy))
                                .foregroundStyle(XMColor.textPrimary)
                            Text("\(DateKey.monthTitle(ym)) · 白蓝渐变分享长图")
                                .font(.system(size: 13))
                                .foregroundStyle(XMColor.textSecondary)
                        }
                        Spacer()
                        GlassIconButton(systemImage: "xmark", tint: XMColor.textPrimary) { dismiss() }
                    }
                    .padding(.top, 6)

                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 26, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.6), lineWidth: 1)
                            }
                            .shadow(color: Color(hex: 0x3EA5FF).opacity(0.16), radius: 22, x: 0, y: 12)

                        shareButton(image)
                    } else {
                        ProgressView("正在生成长图…")
                            .font(.system(size: 14))
                            .padding(.vertical, 90)
                    }

                    Text("分享面板里选「存储图像」即可保存到相册")
                        .font(.system(size: 12))
                        .foregroundStyle(XMColor.textTertiary)
                        .padding(.bottom, 24)
                }
                .padding(.horizontal, 20)
            }
            .scrollIndicators(.hidden)
        }
        .onAppear(perform: renderIfNeeded)
        .onChange(of: ym) { _, _ in renderIfNeeded() }
    }

    private func renderIfNeeded() {
        guard image == nil else { return }
        let model = MonthlyReportModel.make(store: store, ym: ym)
        image = ReportRenderer.render(model)
    }

    @ViewBuilder
    private func shareButton(_ image: UIImage) -> some View {
        let link = ShareLink(
            item: Image(uiImage: image),
            preview: SharePreview("Ledger 月报 · \(DateKey.monthTitle(ym))", image: Image(uiImage: image))
        ) {
            HStack(spacing: 6) {
                Image(systemName: "square.and.arrow.up")
                Text("分享 / 保存到相册")
            }
            .font(XMFont.rounded(16, weight: .semibold))
            .frame(maxWidth: .infinity, minHeight: 48)
        }
        if #available(iOS 26.0, *) {
            link.buttonStyle(.glassProminent).buttonBorderShape(.capsule).controlSize(.large).tint(XMColor.blue)
        } else {
            link.buttonStyle(FallbackProminentButtonStyle(tint: XMColor.blue))
        }
    }
}