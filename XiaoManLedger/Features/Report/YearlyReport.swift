import SwiftUI

// MARK: - 年度账单（12 个月收支 + 分类排行 + 最大单笔），ImageRenderer 3x 渲染分享

struct YearlyReportPoster: View {
    let year: Int
    let stats: YearStats
    let nickname: String

    private let ink = Color(hex: 0x17335E)
    private let sub = Color(hex: 0x5F7699)

    private var maxMonthExpense: Double {
        max(1, stats.monthly.map { $0.expense }.max() ?? 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            heroCard
            monthsCard
            if !stats.slices.isEmpty { topCard }
            if let maxSingle = stats.maxSingle { singleCard(maxSingle) }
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
                    .blur(radius: 70).offset(x: -140, y: 360)
            }
        }
        .environment(\.colorScheme, .light)
    }

    private var header: some View {
        HStack(spacing: 10) {
            LogoBadge(size: 40)
            VStack(alignment: .leading, spacing: 1) {
                Text("Ledger")
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                    .foregroundStyle(ink)
                Text("\(String(year)) 年度账单 · \(nickname)")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(sub)
            }
            Spacer()
            Text("\(year)")
                .font(.system(size: 34, weight: .black, design: .rounded).monospacedDigit())
                .foregroundStyle(Color(hex: 0x3EA5FF).opacity(0.16))
        }
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(String(year)) 年总支出")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.92))
            Text(Money.symbol(stats.expense))
                .font(.system(size: 40, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(.white)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .padding(.top, 8)
            HStack(spacing: 12) {
                Text("收入 \(Money.symbol(stats.income))")
                Rectangle().fill(.white.opacity(0.35)).frame(width: 1, height: 12)
                Text("结余 \(Money.symbol(stats.balance))")
            }
            .font(.system(size: 14, weight: .semibold, design: .rounded))
            .foregroundStyle(.white.opacity(0.95))
            .padding(.top, 6)

            HStack(spacing: 12) {
                miniStat("记账", "\(stats.count) 笔")
                miniStat("有支出月份", "\(stats.monthCount) 个月")
                miniStat("月均支出", Money.symbol(stats.avgMonthExpense))
                if stats.income > 0 { miniStat("储蓄率", "\(Int((stats.savingsRate * 100).rounded()))%") }
            }
            .padding(.top, 16)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .heroBlue(radius: 26)
    }

    private func miniStat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.78))
            Text(value)
                .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }

    private var monthsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("12 个月支出曲线")
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(ink)
            HStack(alignment: .bottom, spacing: 5) {
                ForEach(stats.monthly) { p in
                    VStack(spacing: 4) {
                        Capsule()
                            .fill(LinearGradient(colors: [Color(hex: 0x4FA8FF), Color(hex: 0x0A6BFF)],
                                                 startPoint: .top, endPoint: .bottom))
                            .frame(height: max(3, 74 * CGFloat(p.expense / maxMonthExpense)))
                        Text("\(DateKey.month(of: p.ym))")
                            .font(.system(size: 8.5, weight: .medium))
                            .foregroundStyle(Color(hex: 0x7C8DA6))
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 92, alignment: .bottom)

            let peak = stats.monthly.max { $0.expense < $1.expense }
            if let peak, peak.expense > 0 {
                Text("花钱最多的月份：\(DateKey.month(of: peak.ym)) 月，共 \(Money.symbol(peak.expense))")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(sub)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.white.opacity(0.9), lineWidth: 1)
        }
        .shadow(color: Color(hex: 0x3EA5FF).opacity(0.08), radius: 16, x: 0, y: 8)
    }

    private var topCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("年度支出 TOP\(min(5, stats.slices.count))")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(ink)
                Spacer()
                Text("共 \(stats.expenseCount) 笔支出")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Color(hex: 0x8B9AB0))
            }
            ForEach(Array(stats.slices.prefix(5))) { slice in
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
                            Capsule().fill(Color(xmHex: slice.colorHex))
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
            RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.white.opacity(0.9), lineWidth: 1)
        }
        .shadow(color: Color(hex: 0x3EA5FF).opacity(0.08), radius: 16, x: 0, y: 8)
    }

    private func singleCard(_ tx: Tx) -> some View {
        HStack(spacing: 12) {
            Text("💥").font(.system(size: 22))
            VStack(alignment: .leading, spacing: 2) {
                Text("年度最大一笔")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color(hex: 0x8B9AB0))
                Text("\(tx.date) · \(tx.note.isEmpty ? "未备注" : tx.note)")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(ink)
                    .lineLimit(1)
            }
            Spacer()
            Text(Money.symbol(tx.amount))
                .font(.system(size: 18, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(Color(hex: 0xFF453A))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.white.opacity(0.9), lineWidth: 1)
        }
        .shadow(color: Color(hex: 0x3EA5FF).opacity(0.08), radius: 16, x: 0, y: 8)
    }

    private var footer: some View {
        Text("Ledger · 年度账单 · 小得盈满")
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(Color(hex: 0x7C8DA6))
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.top, 4)
    }
}

@MainActor
enum YearlyReportRenderer {
    static func render(year: Int, stats: YearStats, nickname: String) -> UIImage? {
        let renderer = ImageRenderer(content: YearlyReportPoster(year: year, stats: stats, nickname: nickname))
        renderer.scale = 3
        renderer.isOpaque = true
        return renderer.uiImage
    }
}

struct YearlyReportSheet: View {
    @Environment(LedgerStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var year: Int
    @State private var image: UIImage?

    init(year: Int) {
        _year = State(initialValue: year)
    }

    private var years: [Int] { LedgerMath.availableYears(data: store.data) }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 16) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Ledger 年度账单")
                                .font(XMFont.rounded(24, weight: .heavy))
                                .foregroundStyle(XMColor.textPrimary)
                            Text("\(String(year)) 年 · 白蓝渐变分享长图")
                                .font(.system(size: 13))
                                .foregroundStyle(XMColor.textSecondary)
                        }
                        Spacer()
                        GlassIconButton(systemImage: "xmark", tint: XMColor.textPrimary) { dismiss() }
                    }
                    .padding(.top, 6)

                    if years.count > 1 {
                        GlassSegmented(options: years.map { ($0, "\(String($0)) 年") }, selection: Binding(
                            get: { year },
                            set: { newYear in
                                year = newYear
                                image = nil
                                renderIfNeeded()
                            }
                        ))
                    }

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
    }

    private func renderIfNeeded() {
        if image != nil { return }
        let stats = LedgerMath.yearStats(year: year, data: store.data)
        image = YearlyReportRenderer.render(year: year, stats: stats, nickname: store.settings.nickname)
    }

    @ViewBuilder
    private func shareButton(_ image: UIImage) -> some View {
        let link = ShareLink(
            item: Image(uiImage: image),
            preview: SharePreview("Ledger 年度账单 · \(String(year))", image: Image(uiImage: image))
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