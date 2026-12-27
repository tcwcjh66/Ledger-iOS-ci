import SwiftUI
import UIKit

// MARK: - v3.4 互动月报 + 分享模板库：翻页式月报卡片 + 3 套导出长图模板

enum InteractiveReportStyle: String, CaseIterable, Identifiable {
    case glass, journal, darkNeon
    var id: String { rawValue }
    var title: String {
        switch self {
        case .glass: return "极光玻璃"
        case .journal: return "手账便签"
        case .darkNeon: return "暗夜霓虹"
        }
    }
    var emoji: String {
        switch self {
        case .glass: return "🫧"
        case .journal: return "📒"
        case .darkNeon: return "🌌"
        }
    }
}

struct InteractiveReportView: View {
    @Environment(LedgerStore.self) private var store
    @State private var ym = DateKey.currentYM()
    @State private var page = 0
    @State private var style: InteractiveReportStyle = .glass
    @State private var rendered: UIImage?
    @State private var showShare = false

    private var model: MonthlyReportModel { MonthlyReportModel.make(store: store, ym: ym) }
    private var pageCount: Int { 5 }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("互动月报")
                    monthBar
                    TabView(selection: $page) {
                        coverCard.tag(0)
                        overviewCard.tag(1)
                        categoryCard.tag(2)
                        insightCard.tag(3)
                        personaCard.tag(4)
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                    .frame(height: 388)
                    pageDots
                    templateCard
                    GlassPrimaryButton("生成本月长图 · 分享", systemImage: "square.and.arrow.up") {
                        rendered = InteractiveReportPoster.render(model: model, style: style)
                        Haptics.success()
                        if rendered != nil { showShare = true }
                    }
                    tipCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showShare) {
            NavigationStack {
                ZStack {
                    AuroraBackground()
                    ScrollView {
                        VStack(spacing: 14) {
                            if let rendered {
                                Image(uiImage: rendered).resizable().scaledToFit()
                                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.75), lineWidth: 1))
                                ShareLink(item: Image(uiImage: rendered), preview: SharePreview("Ledger 月报 · \(DateKey.monthTitle(ym))", image: Image(uiImage: rendered))) {
                                    Label("分享 / 保存长图", systemImage: "square.and.arrow.up")
                                        .font(XMFont.rounded(15, weight: .bold)).foregroundStyle(.white)
                                        .frame(maxWidth: .infinity).padding(.vertical, 13)
                                        .background(XMColor.heroGradient, in: Capsule())
                                }.buttonStyle(.plain)
                            }
                        }
                        .padding(20)
                    }
                }
                .navigationTitle("\(style.emoji) \(style.title)月报")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("完成") { showShare = false } } }
            }
            .environment(store)
        }
    }

    private var monthBar: some View {
        HStack(spacing: 10) {
            GlassIconButton(systemImage: "chevron.left", size: 36) { ym = DateKey.shiftMonth(ym, by: -1); page = 0; rendered = nil; Haptics.tap() }
            Spacer()
            VStack(spacing: 1) {
                Text(DateKey.monthTitle(ym)).font(XMFont.rounded(18, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                Text("共 \(model.count) 笔支出 · 左右滑动翻页").font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            }
            Spacer()
            GlassIconButton(systemImage: "chevron.right", size: 36) {
                if ym < DateKey.currentYM() { ym = DateKey.shiftMonth(ym, by: 1); page = 0; rendered = nil; Haptics.tap() }
            }.opacity(ym < DateKey.currentYM() ? 1 : 0.35)
        }
    }

    private var pageDots: some View {
        HStack(spacing: 7) {
            ForEach(0..<pageCount, id: \.self) { i in
                Capsule().fill(i == page ? XMColor.blue : XMColor.textTertiary.opacity(0.3))
                    .frame(width: i == page ? 20 : 7, height: 7)
                    .onTapGesture { withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { page = i } }
            }
        }
        .padding(.top, 2)
    }

    private var coverCard: some View {
        VStack(spacing: 12) {
            Spacer()
            Text("🐳").font(.system(size: 54))
            Text("\(DateKey.monthTitle(ym)) · 月度报告").font(XMFont.rounded(24, weight: .heavy)).foregroundStyle(.white)
            Text("小得盈满，每一笔都算数").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(.white.opacity(0.92))
            RollingNumberText(value: model.expense, font: XMFont.amount(46, weight: .heavy), color: .white).minimumScaleFactor(0.55).lineLimit(1)
            Text("本月总支出 · 收入 \(Money.symbol(model.income)) · 结余 \(Money.symbol(model.balance))")
                .font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.94)).lineLimit(1).minimumScaleFactor(0.7)
            Spacer()
            HStack(spacing: 8) {
                coverPill("预算 \(model.budgetTotal > 0 ? "\(Int(min(999, model.budgetPct * 100)))%" : "未设")", "🎯")
                coverPill("支出 \(model.count) 笔", "🧾")
                coverPill(model.topSlices.first?.name ?? "暂无分类", "🏆")
            }
            Spacer().frame(height: 4)
        }
        .padding(20).frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(XMColor.heroGradient, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(.white.opacity(0.6), lineWidth: 1))
        .shadow(color: XMColor.blue.opacity(0.22), radius: 16, y: 8)
    }

    private func coverPill(_ text: String, _ emoji: String) -> some View {
        Text("\(emoji) \(text)").font(.system(size: 11.5, weight: .bold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, 10).padding(.vertical, 6).background(.white.opacity(0.18), in: Capsule())
    }

    private var overviewCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("💡 本月概览").font(XMFont.rounded(20, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
            HStack(spacing: 10) {
                statBox("收入", model.income, XMColor.green)
                statBox("支出", model.expense, XMColor.blue)
                statBox("结余", model.balance, model.balance >= 0 ? XMColor.mint : XMColor.red)
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("预算使用").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                    Spacer()
                    Text(model.budgetTotal > 0 ? "已用 \(Int(min(999, model.budgetPct * 100)))% · 剩余 \(Money.symbol(model.budgetLeft))" : "还没设总预算").font(.system(size: 12.5, weight: .bold)).foregroundStyle(model.budgetLeft < 0 ? XMColor.red : XMColor.blue)
                }
                TrackBar(progress: min(1, max(0, model.budgetPct)), tint: model.budgetPct > 1 ? XMColor.orange : XMColor.blue, height: 10)
            }
            Spacer()
            Text("每天花一点，月底不慌张。点下方圆点继续看分类排行 →").font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textTertiary)
        }
        .padding(18).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).glassCard(radius: 28)
    }

    private func statBox(_ title: String, _ value: Double, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
            Text(Money.symbol(value)).font(XMFont.amount(16, weight: .heavy)).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(10).frame(maxWidth: .infinity, alignment: .leading).background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var categoryCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("🍩 分类排行 TOP5").font(XMFont.rounded(20, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
            if model.topSlices.isEmpty {
                EmptyStateView(icon: "🍩", title: "这个月还没有支出", message: "记几笔之后再来看分类排行")
            } else {
                ForEach(Array(model.topSlices.enumerated()), id: \.element.id) { pair in
                    let s = pair.element
                    VStack(spacing: 5) {
                        HStack(spacing: 8) {
                            Text("\(pair.offset + 1). \(s.name)").font(XMFont.rounded(14.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                            Spacer()
                            Text(Money.symbol(s.amount) + " · \(Int(s.ratio * 100))%").font(.system(size: 12.5, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                        }
                        TrackBar(progress: max(0.02, s.ratio), tint: Color(xmHex: s.colorHex), height: 8)
                    }
                }
            }
            Spacer()
        }
        .padding(18).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).glassCard(radius: 28)
    }

    private var insightCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("🔮 本月洞察").font(XMFont.rounded(20, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
            if model.insights.isEmpty {
                Text("多记几笔，小鲸鱼就会开始分析你的消费节奏啦。").font(.system(size: 13, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            } else {
                ForEach(Array(model.insights.enumerated()), id: \.offset) { pair in
                    HStack(alignment: .top, spacing: 8) {
                        Text(pair.element.icon).font(.system(size: 16))
                        Text(pair.element.text).font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textPrimary).lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
            Spacer()
        }
        .padding(18).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).glassCard(radius: 28)
    }

    private var personaCard: some View {
        let persona = PersonalityEngine.analyze(txs: store.data.transactions, categories: store.categories, now: Date())
        return VStack(spacing: 12) {
            Spacer()
            Text(persona.emoji).font(.system(size: 56))
            Text(persona.title).font(XMFont.rounded(26, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
            Text(persona.subtitle).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                .multilineTextAlignment(.center).lineSpacing(3)
            HStack(spacing: 8) {
                ForEach(Array(persona.traits.prefix(3).enumerated()), id: \.offset) { pair in
                    Text(pair.element).font(.system(size: 11.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(XMColor.funGradients[pair.offset % XMColor.funGradients.count].opacity(0.4), in: Capsule())
                }
            }
            Spacer()
            Text("这是根据全部真实账单算出来的消费人格，下面选个模板生成月度长图分享吧 ↓").font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textTertiary).multilineTextAlignment(.center)
        }
        .padding(20).frame(maxWidth: .infinity, maxHeight: .infinity).glassCard(radius: 28)
    }

    private var templateCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "分享模板库", trailingText: "3 套长图风格")
            HStack(spacing: 10) {
                ForEach(InteractiveReportStyle.allCases) { s in
                    Button {
                        style = s; rendered = nil; Haptics.tap()
                    } label: {
                        VStack(spacing: 5) {
                            Text(s.emoji).font(.system(size: 24))
                            Text(s.title).font(XMFont.rounded(12.5, weight: .bold)).foregroundStyle(style == s ? .white : XMColor.textPrimary)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                        .background(style == s ? AnyShapeStyle(XMColor.heroGradient) : AnyShapeStyle(Color.white.opacity(0.55)), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("选择\(s.title)模板")
                }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var tipCard: some View {
        HStack(alignment: .top, spacing: 10) {
            Text("📱").font(.system(size: 20))
            Text("左右滑动上面的卡片就是互动月报：封面、概览、分类排行、洞察、消费人格一页页翻。生成长图完全在本机用 ImageRenderer 渲染，不联网也不上传。")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(3)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
    }
}

// MARK: - 1250×2200 月报长图（3 套模板）

struct InteractiveReportPoster: View {
    let model: MonthlyReportModel
    let style: InteractiveReportStyle

    @MainActor
    static func render(model: MonthlyReportModel, style: InteractiveReportStyle) -> UIImage? {
        let renderer = ImageRenderer(content: InteractiveReportPoster(model: model, style: style).frame(width: 420, height: 740).environment(\.colorScheme, .light))
        renderer.scale = 3
        renderer.isOpaque = true
        return renderer.uiImage
    }

    private var dark: Bool { style == .darkNeon }
    private var ink: Color { dark ? .white : Color(hex: 0x17335E) }
    private var sub: Color { dark ? Color.white.opacity(0.72) : Color(hex: 0x5F7699) }

    var body: some View {
        ZStack {
            background
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text(style == .journal ? "📒 手账月报" : (dark ? "🌌 霓虹月报" : "🫧 Ledger 月报"))
                        .font(.system(size: 16, weight: .heavy, design: .rounded)).foregroundStyle(ink)
                    Spacer()
                    Text(DateKey.monthTitle(model.ym)).font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(sub)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("本月总支出").font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(sub)
                    Text(Money.symbol(model.expense)).font(.system(size: 46, weight: .heavy, design: .rounded).monospacedDigit()).foregroundStyle(dark ? Color(hex: 0x7FE3FF) : Color(hex: 0x2B93F5)).lineLimit(1).minimumScaleFactor(0.55)
                    Text("收入 \(Money.symbol(model.income)) · 结余 \(Money.symbol(model.balance)) · \(model.count) 笔支出")
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded)).foregroundStyle(sub)
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                .background(cardFill, in: RoundedRectangle(cornerRadius: 22, style: .continuous))

                VStack(alignment: .leading, spacing: 9) {
                    Text("TOP 分类").font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundStyle(ink)
                    if model.topSlices.isEmpty {
                        Text("本月还没有支出记录").font(.system(size: 12, weight: .medium)).foregroundStyle(sub)
                    } else {
                        ForEach(Array(model.topSlices.prefix(5).enumerated()), id: \.element.id) { pair in
                            let s = pair.element
                            HStack(spacing: 8) {
                                Text(s.name).font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(ink).frame(width: 62, alignment: .leading).lineLimit(1)
                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill((dark ? Color.white : Color(hex: 0x3EA5FF)).opacity(0.14))
                                        Capsule().fill(Color(xmHex: s.colorHex)).frame(width: max(8, geo.size.width * min(1, max(0.03, s.ratio))))
                                    }
                                }.frame(height: 10)
                                Text(Money.symbol(s.amount)).font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(ink).frame(width: 68, alignment: .trailing)
                            }
                        }
                    }
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                .background(cardFill, in: RoundedRectangle(cornerRadius: 22, style: .continuous))

                VStack(alignment: .leading, spacing: 8) {
                    Text("小鲸鱼洞察").font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundStyle(ink)
                    ForEach(Array(model.insights.prefix(2).enumerated()), id: \.offset) { pair in
                        Text("\(pair.element.icon) \(pair.element.text)").font(.system(size: 12, weight: .medium, design: .rounded)).foregroundStyle(sub).lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                .background(cardFill, in: RoundedRectangle(cornerRadius: 22, style: .continuous))

                Spacer(minLength: 0)
                HStack {
                    Text("Ledger · 小得盈满 · 数据只在本机").font(.system(size: 10.5, weight: .bold, design: .rounded)).foregroundStyle(sub)
                    Spacer()
                    Text("🐳").font(.system(size: 22))
                }
            }
            .padding(26)
        }
    }

    private var background: some View {
        Group {
            switch style {
            case .glass:
                LinearGradient(colors: [Color(hex: 0xFFFFFF), Color(hex: 0xEAF7FF), Color(hex: 0xD6F0FF)], startPoint: .top, endPoint: .bottom)
            case .journal:
                ZStack {
                    Color(hex: 0xFFFBF2)
                    VStack(spacing: 22) { ForEach(0..<32, id: \.self) { _ in Rectangle().fill(Color(hex: 0xE8DDC8).opacity(0.55)).frame(height: 1) } }.padding(.top, 26)
                    Rectangle().fill(Color(hex: 0xFF9F9F).opacity(0.45)).frame(width: 2).padding(.leading, 34).frame(maxWidth: .infinity, alignment: .leading)
                }
            case .darkNeon:
                LinearGradient(colors: [Color(hex: 0x0B1526), Color(hex: 0x142B55), Color(hex: 0x1F3B7A)], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
        }
    }

    private var cardFill: Color {
        switch style {
        case .glass: return Color.white.opacity(0.78)
        case .journal: return Color(hex: 0xFFF3D9).opacity(0.9)
        case .darkNeon: return Color.white.opacity(0.10)
        }
    }
}