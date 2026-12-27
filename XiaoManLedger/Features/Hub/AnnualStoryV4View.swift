import SwiftUI
import UIKit

// MARK: - 年度可视化大片 4.0：动态图表 + 分类流向 + 净资产曲线 + 可分享海报

struct AnnualStoryV4View: View {
    @Environment(LedgerStore.self) private var store

    @State private var year: Int = Int(DateKey.todayKey().prefix(4)) ?? 2026
    @State private var appeared = false
    @State private var posterImage: UIImage?
    @State private var posterURL: URL?
    @State private var posterError: String?

    private var currentYear: Int { Int(DateKey.todayKey().prefix(4)) ?? 2026 }

    private var story: AnnualStoryV4 {
        AnnualStoryEngine.make(
            data: store.data, year: year,
            netWorthPoints: store.netWorthTrend(months: 12),
            now: Date()
        )
    }

    var body: some View {
        let s = story
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("年度大片 4.0")
                    yearBar
                    heroCard(s)
                    statGrid(s)
                    monthlyCard(s)
                    categoryFlowCard(s)
                    netWorthCard
                    badgesCard(s)
                    if !s.merchants.isEmpty { merchantCard(s) }
                    posterCard(s)
                    videoLinkCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                withAnimation(.spring(response: 0.75, dampingFraction: 0.82)) { appeared = true }
            }
        }
        .onChange(of: year) { _, _ in
            appeared = false
            posterImage = nil; posterURL = nil; posterError = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                withAnimation(.spring(response: 0.75, dampingFraction: 0.82)) { appeared = true }
            }
        }
    }

    // MARK: 年份切换

    private var yearBar: some View {
        HStack(spacing: 12) {
            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { year -= 1 }
            } label: {
                Image(systemName: "chevron.left").font(.system(size: 13, weight: .bold)).foregroundStyle(XMColor.blue)
                    .frame(width: 34, height: 34).background(Color.white.opacity(0.65), in: Circle())
            }
            .buttonStyle(.plain)
            Spacer()
            VStack(spacing: 1) {
                Text("\(year) 年度账本大片").font(XMFont.rounded(17, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                Text("每一个数字，都是你认真生活的证据").font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textTertiary)
            }
            Spacer()
            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { year += 1 }
            } label: {
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(year < currentYear ? XMColor.blue : XMColor.textTertiary.opacity(0.4))
                    .frame(width: 34, height: 34).background(Color.white.opacity(0.65), in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(year >= currentYear)
        }
    }

    // MARK: 主视觉

    private func heroCard(_ s: AnnualStoryV4) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("🎬 \(s.year) · ANNUAL STORY").font(.system(size: 11.5, weight: .heavy)).foregroundStyle(.white.opacity(0.86)).kerning(0.8)
                Spacer()
                FunPill(text: "共 \(s.txCount) 笔", emoji: "🧾", index: 1)
            }
            Text(s.txCount == 0 ? "这一年还没有记账" : "这一年，你认真花过 \(Money.symbol(s.totalExpense))")
                .font(XMFont.rounded(24, weight: .heavy)).foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true).minimumScaleFactor(0.7)
            Text(s.txCount == 0 ? "记下一笔，明年的年度大片就有主角了。" : "有支出的日子 \(s.activeDays) 天 · 最长连续记账 \(s.longestStreak) 天 · 没花钱的日子 \(s.noSpendDays) 天")
                .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white.opacity(0.93)).lineSpacing(2)
            if let top = s.topCategory, s.txCount > 0 {
                HStack(spacing: 8) {
                    Text(top.icon).font(.system(size: 18))
                    Text("年度 C 位：\(top.name) · \(Money.symbol(top.amount))")
                        .font(.system(size: 12.5, weight: .bold)).foregroundStyle(.white)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 11).padding(.vertical, 8)
                .background(.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [Color(hex: 0x6FB8FF), Color(hex: 0x9AD8FF), Color(hex: 0xD7EEFF)],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 28, style: .continuous)
        )
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.65), lineWidth: 1))
        .shadow(color: XMColor.blue.opacity(0.22), radius: 18, y: 8)
    }

    private func statGrid(_ s: AnnualStoryV4) -> some View {
        let items: [(icon: String, title: String, value: String, tint: Color)] = [
            ("💸", "全年支出", Money.symbol(s.totalExpense), XMColor.blue),
            ("💰", "全年收入", Money.symbol(s.totalIncome), XMColor.green),
            ("🏦", "年度结余", (s.netSaved >= 0 ? "+" : "−") + Money.symbol(abs(s.netSaved)), s.netSaved >= 0 ? XMColor.teal : XMColor.red),
            ("📅", "有支出天数", "\(s.activeDays) 天", XMColor.indigo)
        ]
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 5) {
                        Text(item.icon).font(.system(size: 14))
                        Text(item.title).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                    }
                    Text(item.value).font(XMFont.amount(17.5, weight: .heavy)).foregroundStyle(item.tint)
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
                .padding(12).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 20)
            }
        }
    }

    // MARK: 月度柱状图

    private func monthlyCard(_ s: AnnualStoryV4) -> some View {
        let maxV = max(1, s.monthlyExpense.max() ?? 1)
        return VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text("📊 十二个月消费脉搏").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                if let p = s.peakMonth { Text("峰值 \(p + 1) 月").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.blue) }
            }
            HStack(alignment: .bottom, spacing: 5) {
                ForEach(0..<12, id: \.self) { i in
                    let v = s.monthlyExpense[i]
                    let ratio = CGFloat(v / maxV)
                    VStack(spacing: 4) {
                        if let p = s.peakMonth, p == i, v > 0 {
                            Text(shortMoney(v)).font(.system(size: 9, weight: .heavy)).foregroundStyle(XMColor.blue).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(
                                LinearGradient(colors: (s.peakMonth == i ? [Color(hex: 0x3E9BFF), Color(hex: 0x77C8FF)] : [Color(hex: 0x8FC7FF), Color(hex: 0xC9E8FF)]),
                                               startPoint: .top, endPoint: .bottom)
                            )
                            .frame(height: max(5, 118 * ratio * (appeared ? 1 : 0.06)))
                            .overlay(alignment: .bottom) {
                                if v == 0 {
                                    Capsule().fill(Color.white.opacity(0.55)).frame(height: 3)
                                }
                            }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .overlay(alignment: .bottom) {
                        Text("\(i + 1)").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
                            .offset(y: 15)
                    }
                    .padding(.bottom, 16)
                }
            }
            .frame(height: 138)
            HStack(spacing: 12) {
                Text("最高 \(s.peakMonth.map { "\($0 + 1) 月" } ?? "—")").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                Text("最低 \(s.quietestMonth.map { "\($0 + 1) 月" } ?? "—")").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                Spacer()
                Text("平均每消费日 \(Money.symbol(s.averagePerSpendDay))").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    // MARK: 分类流向

    private func categoryFlowCard(_ s: AnnualStoryV4) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Text("🌊").font(.system(size: 17))
                Text("支出流向 · 钱都去了哪里").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            }
            if s.categories.isEmpty {
                Text("这一年还没有支出记录。").font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            } else {
                HStack(spacing: 6) {
                    Text("全年支出").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                        .padding(.horizontal, 10).padding(.vertical, 5).background(XMColor.blue, in: Capsule())
                    Image(systemName: "arrow.right").font(.system(size: 10, weight: .bold)).foregroundStyle(XMColor.textTertiary)
                    Text("按分类分流").font(.system(size: 11, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                }
                ForEach(Array(s.categories.enumerated()), id: \.element.id) { idx, flow in
                    VStack(spacing: 5) {
                        HStack(spacing: 8) {
                            Text(flow.icon).font(.system(size: 16))
                            Text(flow.name).font(.system(size: 13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                            Spacer()
                            Text(Money.symbol(flow.amount)).font(XMFont.amount(13.5, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                            Text("\(Int(flow.share * 100))%").font(.system(size: 11.5, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                                .frame(width: 38, alignment: .trailing)
                        }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color(xmHex: flow.colorHex).opacity(0.14))
                                Capsule()
                                    .fill(LinearGradient(colors: [Color(xmHex: flow.colorHex).opacity(0.9), Color(xmHex: flow.colorHex).opacity(0.55)], startPoint: .leading, endPoint: .trailing))
                                    .frame(width: max(6, geo.size.width * CGFloat(max(0.015, flow.share)) * (appeared ? 1 : 0.05)))
                            }
                        }
                        .frame(height: 10)
                    }
                    .animation(.spring(response: 0.65, dampingFraction: 0.82).delay(Double(idx) * 0.04), value: appeared)
                }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    // MARK: 净资产曲线

    private var netWorthCard: some View {
        let points = store.netWorthTrend(months: 12)
        let values = points.map { $0.net }
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("📈 近 12 个月净资产曲线").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                if let last = points.last {
                    Text(Money.symbol(last.net)).font(XMFont.amount(14, weight: .heavy)).foregroundStyle(last.net >= 0 ? XMColor.blue : XMColor.red)
                }
            }
            if values.count >= 2 {
                let diff = (values.last ?? 0) - (values.first ?? 0)
                Text("较一年前 \((diff >= 0 ? "+" : "−"))\(Money.symbol(abs(diff)))")
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(diff >= 0 ? XMColor.teal : XMColor.red)
                NetWorthLineChart(values: values)
                    .frame(height: 110)
                HStack {
                    Text(points.first?.label ?? "").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
                    Spacer()
                    Text(points[points.count / 2].label).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
                    Spacer()
                    Text(points.last?.label ?? "").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
                }
            } else {
                Text("记满两个月后，这里会画出你的净资产曲线。").font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    // MARK: 年度徽章

    private func badgesCard(_ s: AnnualStoryV4) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("🏅").font(.system(size: 17))
                Text("年度成就徽章").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Text("\(s.badges.count) 枚").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
            }
            if s.badges.isEmpty {
                Text("今年还没有流水，先记几笔，徽章就会亮起来。").font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(s.badges) { b in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(b.icon).font(.system(size: 24))
                            Text(b.title).font(XMFont.rounded(13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(2)
                            Text(b.detail).font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(12).frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
                        .background(Color.white.opacity(0.42), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.65), lineWidth: 0.8))
                    }
                }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func merchantCard(_ s: AnnualStoryV4) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("🏪 年度常去商户 / 备注 Top").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            ForEach(Array(s.merchants.enumerated()), id: \.element.id) { idx, m in
                HStack(spacing: 9) {
                    Text("\(idx + 1)").font(XMFont.rounded(12, weight: .heavy)).foregroundStyle(.white)
                        .frame(width: 24, height: 24).background(XMColor.blue.opacity(idx == 0 ? 0.95 : 0.55), in: Circle())
                    Text(m.name).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                    Spacer(minLength: 0)
                    Text("×\(m.count)").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
                    Text(Money.symbol(m.amount)).font(XMFont.amount(13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                        .frame(width: 86, alignment: .trailing)
                }
                if m.id != s.merchants.last?.id { Divider().opacity(0.25) }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    // MARK: 海报

    private func posterCard(_ s: AnnualStoryV4) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text("🖼️ 年度大片海报").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                FunPill(text: "3× 高清", emoji: "✨", index: 5)
            }
            Text("把这一年的消费脉搏排成一张竖版海报，保存到相册或发给朋友。")
                .font(.system(size: 12.2, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            GlassPrimaryButton("生成年度海报", systemImage: "photo.on.rectangle.angled", isEnabled: s.txCount > 0) {
                renderPoster(s)
            }
            if let posterError {
                Text("⚠️ \(posterError)").font(.system(size: 12, weight: .semibold)).foregroundStyle(XMColor.red)
            }
            if let posterImage {
                Image(uiImage: posterImage)
                    .resizable().scaledToFit()
                    .frame(maxHeight: 430)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .shadow(color: XMColor.blue.opacity(0.18), radius: 14, y: 6)
                    .frame(maxWidth: .infinity)
            }
            if let posterURL {
                ShareLink(item: posterURL) {
                    HStack(spacing: 7) {
                        Image(systemName: "square.and.arrow.up")
                        Text("分享 / 存储年度海报")
                    }
                    .font(XMFont.rounded(14.5, weight: .semibold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(XMColor.blue, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    @MainActor
    private func renderPoster(_ s: AnnualStoryV4) {
        posterError = nil
        let renderer = ImageRenderer(content: AnnualStoryPoster(story: s))
        renderer.scale = 3
        renderer.proposedSize = ProposedViewSize(width: 390, height: 844)
        guard let img = renderer.uiImage, let data = img.pngData() else {
            posterError = "海报渲染失败，请稍后再试。"
            return
        }
        do {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("Ledger-\(s.year)-年度大片.png")
            try data.write(to: url, options: .atomic)
            posterImage = img
            posterURL = url
            Haptics.success()
            store.showToast("年度海报已生成，可分享或存储", style: .success)
        } catch {
            posterError = "保存海报失败：\(error.localizedDescription)"
        }
    }

    private var videoLinkCard: some View {
        NavigationLink(value: HubDestination.yearVideo) {
            HStack(spacing: 12) {
                Text("🎥").font(.system(size: 26))
                    .frame(width: 48, height: 48)
                    .background(XMColor.funGradients[3], in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text("还想来支动态短片？").font(XMFont.rounded(15.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    Text("15 秒竖版年度回顾短片，本机渲染可直接分享").font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textTertiary)
            }
            .padding(13).glassCard(radius: 24, interactive: true)
        }
        .buttonStyle(.plain)
    }

    private func shortMoney(_ v: Double) -> String {
        if v >= 10000 { return String(format: "%.1f万", v / 10000) }
        return String(format: "%.0f", v)
    }
}

// MARK: - 净资产折线图

struct NetWorthLineChart: View {
    let values: [Double]

    var body: some View {
        GeometryReader { geo in
            let minV = values.min() ?? 0
            let maxV = values.max() ?? 1
            let span = max(1, maxV - minV)
            let w = geo.size.width
            let h = geo.size.height
            let pts: [CGPoint] = values.enumerated().map { i, v in
                let x = values.count <= 1 ? w / 2 : CGFloat(i) / CGFloat(values.count - 1) * w
                let y = h - 10 - CGFloat((v - minV) / span) * max(1, h - 20)
                return CGPoint(x: x, y: y)
            }
            ZStack {
                // 面积填充
                Path { p in
                    guard let first = pts.first else { return }
                    p.move(to: CGPoint(x: first.x, y: h))
                    p.addLine(to: first)
                    for pt in pts.dropFirst() { p.addLine(to: pt) }
                    if let last = pts.last { p.addLine(to: CGPoint(x: last.x, y: h)) }
                    p.closeSubpath()
                }
                .fill(LinearGradient(colors: [XMColor.blue.opacity(0.22), XMColor.blue.opacity(0.01)], startPoint: .top, endPoint: .bottom))
                // 折线
                Path { p in
                    guard let first = pts.first else { return }
                    p.move(to: first)
                    for pt in pts.dropFirst() { p.addLine(to: pt) }
                }
                .stroke(LinearGradient(colors: [XMColor.blue.opacity(0.65), XMColor.blue], startPoint: .leading, endPoint: .trailing),
                        style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
                if let last = pts.last {
                    Circle().fill(Color.white).frame(width: 9, height: 9)
                        .overlay(Circle().strokeBorder(XMColor.blue, lineWidth: 2.5))
                        .position(last)
                }
            }
        }
    }
}

// MARK: - 年度海报

struct AnnualStoryPoster: View {
    let story: AnnualStoryV4

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0xFFFFFF), Color(hex: 0xEAF5FF), Color(hex: 0xCFE9FF)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()
            // 背景光斑
            Circle().fill(Color(hex: 0x7CC4FF).opacity(0.20)).frame(width: 280, height: 280).offset(x: 130, y: -260)
            Circle().fill(Color.white.opacity(0.65)).frame(width: 220, height: 220).offset(x: -140, y: 250)

            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("LEDGER · ANNUAL STORY").font(.system(size: 10.5, weight: .heavy)).foregroundStyle(Color(hex: 0x3E8FE8)).kerning(1.2)
                        Text("\(story.year) 我的年度账本大片").font(.system(size: 23, weight: .heavy, design: .rounded)).foregroundStyle(Color(hex: 0x14345C))
                    }
                    Spacer()
                    Text("🐳").font(.system(size: 34))
                }
                .padding(.top, 6)

                VStack(alignment: .leading, spacing: 4) {
                    Text("全年支出").font(.system(size: 12, weight: .bold)).foregroundStyle(Color(hex: 0x56708F))
                    Text(Money.symbol(story.totalExpense)).font(.system(size: 42, weight: .heavy, design: .rounded)).foregroundStyle(Color(hex: 0x1E6FE0))
                        .minimumScaleFactor(0.6).lineLimit(1)
                    Text("记了 \(story.txCount) 笔 · 有支出 \(story.activeDays) 天 · 连续记账 \(story.longestStreak) 天")
                        .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(Color(hex: 0x56708F))
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.white.opacity(0.9), lineWidth: 1))

                // 月度柱
                let maxV = max(1, story.monthlyExpense.max() ?? 1)
                VStack(alignment: .leading, spacing: 8) {
                    Text("十二个月消费脉搏").font(.system(size: 12.5, weight: .heavy)).foregroundStyle(Color(hex: 0x14345C))
                    HStack(alignment: .bottom, spacing: 5) {
                        ForEach(0..<12, id: \.self) { i in
                            let v = story.monthlyExpense[i]
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(i == story.peakMonth ? Color(hex: 0x3E8FE8) : Color(hex: 0xA9D5FF))
                                .frame(maxWidth: .infinity)
                                .frame(height: max(4, 70 * CGFloat(v / maxV)), alignment: .bottom)
                        }
                    }
                    .frame(height: 74, alignment: .bottom)
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.66), in: RoundedRectangle(cornerRadius: 20, style: .continuous))

                // 分类
                VStack(alignment: .leading, spacing: 8) {
                    Text("钱都去了哪里").font(.system(size: 12.5, weight: .heavy)).foregroundStyle(Color(hex: 0x14345C))
                    ForEach(Array(story.categories.prefix(4))) { flow in
                        HStack(spacing: 8) {
                            Text(flow.icon).font(.system(size: 15))
                            Text(flow.name).font(.system(size: 12.5, weight: .bold)).foregroundStyle(Color(hex: 0x14345C)).frame(width: 78, alignment: .leading)
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Color(hex: 0xDCEEFF))
                                    Capsule().fill(Color(xmHex: flow.colorHex))
                                        .frame(width: max(5, geo.size.width * CGFloat(max(0.02, flow.share))))
                                }
                            }
                            .frame(height: 8)
                            Text("\(Int(flow.share * 100))%").font(.system(size: 11, weight: .heavy)).foregroundStyle(Color(hex: 0x56708F))
                                .frame(width: 34, alignment: .trailing)
                        }
                    }
                    if story.categories.isEmpty {
                        Text("今年还没有支出记录").font(.system(size: 12, weight: .medium)).foregroundStyle(Color(hex: 0x56708F))
                    }
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.66), in: RoundedRectangle(cornerRadius: 20, style: .continuous))

                // 徽章
                if !story.badges.isEmpty {
                    HStack(spacing: 8) {
                        ForEach(story.badges.prefix(3)) { b in
                            VStack(spacing: 3) {
                                Text(b.icon).font(.system(size: 20))
                                Text(b.title).font(.system(size: 9.5, weight: .bold)).foregroundStyle(Color(hex: 0x14345C))
                                    .lineLimit(1).minimumScaleFactor(0.7)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9).padding(.horizontal, 4)
                            .background(Color.white.opacity(0.7), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }
                }

                Spacer(minLength: 0)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        if let top = story.topCategory {
                            Text("年度 C 位：\(top.icon) \(top.name) · \(Money.symbol(top.amount))")
                                .font(.system(size: 11.5, weight: .bold)).foregroundStyle(Color(hex: 0x14345C))
                        }
                        Text("全年收入 \(Money.symbol(story.totalIncome)) · 结余 \(Money.symbol(story.netSaved))")
                            .font(.system(size: 10.5, weight: .semibold)).foregroundStyle(Color(hex: 0x56708F))
                    }
                    Spacer()
                    Text("Ledger · 小账本").font(.system(size: 10.5, weight: .heavy)).foregroundStyle(Color(hex: 0x3E8FE8))
                }
            }
            .padding(.horizontal, 24).padding(.vertical, 20)
        }
        .frame(width: 390, height: 844)
    }
}