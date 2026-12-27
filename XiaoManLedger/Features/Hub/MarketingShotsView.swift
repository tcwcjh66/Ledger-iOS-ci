import SwiftUI
import UIKit

// MARK: - 营销截图生成器：用真实账本数据一键渲染 6 张 1320×2868（6.9 英寸）App Store 风格长图

struct MarketingShotsView: View {
    @Environment(LedgerStore.self) private var store
    @State private var images: [UIImage] = []
    @State private var isGenerating = false
    @State private var tip: String?
    @State private var template: PosterTemplate = .classic
    @State private var titles: [String] = PosterTemplate.classic.titles

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("营销截图")
                    introCard
                    templatePicker
                    GlassPrimaryButton(isGenerating ? "正在渲染…" : "一键生成 6 张「\(template.title)」长图", systemImage: "sparkles", isEnabled: !isGenerating) {
                        generate()
                    }
                    ForEach(Array(images.enumerated()), id: \.offset) { pair in
                        let idx = pair.offset
                        let img = pair.element
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("0\(idx + 1) · \(idx < titles.count ? titles[idx] : "")").font(XMFont.rounded(15.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                                Spacer()
                                Text("1320×2868").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
                            }
                            Image(uiImage: img)
                                .resizable().scaledToFit()
                                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.7), lineWidth: 1))
                            ShareLink(item: Image(uiImage: img), preview: SharePreview("Ledger 营销图 0\(idx + 1)", image: Image(uiImage: img))) {
                                Label("分享 / 保存到相册", systemImage: "square.and.arrow.up")
                                    .font(XMFont.rounded(14, weight: .bold)).foregroundStyle(XMColor.blue)
                                    .frame(maxWidth: .infinity).padding(.vertical, 10)
                                    .background(Color.white.opacity(0.6), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
                    }
                    if let tip {
                        Text(tip).font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                    }
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var introCard: some View {
        HStack(alignment: .top, spacing: 12) {
            MascotOrb(emoji: "📸", size: 46, gradientIndex: 5)
            VStack(alignment: .leading, spacing: 3) {
                Text("App Store 截图不用再手动截啦").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Text("用你当前账本的真实数据渲染 6 张竖版宣传图：首页主视觉 / 三秒记一笔 / 智能导入 / 数据洞察 / 灵动岛小组件 / 年度账单与隐私。3x 渲染 1320×2868，可直接上传 App Store Connect。")
                    .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(3)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private var templatePicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("海报模板 2.0").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Text("5 套风格 · 同一份真实账单").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(PosterTemplate.allCases.enumerated()), id: \.offset) { pair in
                        let t = pair.element
                        let on = template == t
                        Button {
                            template = t
                            tip = nil
                            Haptics.tap()
                        } label: {
                            HStack(spacing: 6) {
                                Text(t.emoji).font(.system(size: 16))
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(t.title).font(XMFont.rounded(13.5, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                                    Text(t.tagline).font(.system(size: 9.5, weight: .semibold)).foregroundStyle(XMColor.textTertiary).lineLimit(1)
                                }
                            }
                            .padding(.horizontal, 11).padding(.vertical, 8)
                            .background(on ? AnyShapeStyle(XMColor.funGradients[pair.offset % XMColor.funGradients.count].opacity(0.7)) : AnyShapeStyle(Color.white.opacity(0.6)), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(on ? XMColor.blue.opacity(0.45) : Color.white.opacity(0.85), lineWidth: 1.2))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 1)
            }
            Text("切换模板后再点生成，即可得到不同风格的 6 张图（当前已生成的可继续分享）。")
                .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textTertiary)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func generate() {
        isGenerating = true
        tip = nil
        let input = MarketingInput(store: store)
        let picked = template
        let pickedTitles = picked.titles
        DispatchQueue.main.async {
            var out: [UIImage] = []
            for i in 0..<6 {
                let view = MarketingPoster(index: i, input: input, template: picked).frame(width: 440, height: 956)
                let renderer = ImageRenderer(content: view.environment(\.colorScheme, .light))
                renderer.scale = 3
                renderer.isOpaque = true
                if let img = renderer.uiImage { out.append(img) }
            }
            images = out
            titles = pickedTitles
            isGenerating = false
            tip = out.count == 6 ? "已生成 6 张「\(picked.title)」模板，可逐张分享或保存到相册。" : "已生成 \(out.count) 张（部分渲染失败可重试）。"
        }
    }
}

/// 渲染用的数据快照（值类型，避免在异步渲染里读 @Observable）
struct MarketingInput {
    let nickname: String
    let monthTitle: String
    let monthExpense: Double
    let monthIncome: Double
    let totalBudget: Double
    let netWorth: Double
    let txCount: Int
    let topCategories: [(name: String, icon: String, amount: Double, color: String)]
    let topExpenseName: String
    let topExpenseAmount: Double
    let yearlyExpense: Double
    let yearlyIncome: Double
    let yearlyCount: Int
    let budgetPct: Double
    let remaining: Double

    @MainActor
    init(store: LedgerStore) {
        let now = Date()
        let ym = DateKey.currentYM(now: now)
        let st = store.monthStats(ym)
        let nw = store.netWorth()
        let slices = LedgerMath.expenseSlices(st, categories: store.categories)
        let ys = LedgerMath.yearStats(year: DateKey.year(of: ym), data: store.data)
        nickname = store.settings.nickname
        monthTitle = "\(DateKey.month(of: ym))月"
        monthExpense = st.expense
        monthIncome = st.income
        totalBudget = store.settings.totalBudget
        netWorth = nw.net
        txCount = store.data.transactions.count
        topCategories = slices.prefix(4).map { ($0.name, $0.icon, $0.amount, $0.colorHex) }
        topExpenseName = ys.topCategory?.name ?? "餐饮"
        topExpenseAmount = ys.topCategory?.amount ?? st.expense
        yearlyExpense = ys.expense
        yearlyIncome = ys.income
        yearlyCount = ys.count
        budgetPct = totalBudget > 0 ? st.expense / totalBudget : 0
        remaining = totalBudget - st.expense
    }
}

/// 海报模板 2.0：同一份真实账单，5 套完全不同的视觉表达
enum PosterTemplate: String, CaseIterable, Identifiable {
    case classic, magazine, comic, receipt, arcade
    var id: String { rawValue }
    var title: String {
        switch self {
        case .classic: return "玻璃经典"
        case .magazine: return "杂志封面"
        case .comic: return "波普漫画"
        case .receipt: return "收银小票"
        default: return "游戏结算"
        }
    }
    var emoji: String {
        switch self {
        case .classic: return "🫧"
        case .magazine: return "📰"
        case .comic: return "💥"
        case .receipt: return "🧾"
        default: return "🎮"
        }
    }
    var tagline: String {
        switch self {
        case .classic: return "白蓝液态玻璃"
        case .magazine: return "大刊排版"
        case .comic: return "粗描边波普"
        case .receipt: return "等宽热敏纸"
        default: return "像素街机 VICTORY"
        }
    }
    var titles: [String] {
        switch self {
        case .classic: return ["一屏看清本月", "三秒记一笔", "智能导入账单", "点一下柱子看懂每一天", "预算随时可见", "年度账单与隐私"]
        case .magazine: return ["本月封面故事", "三秒记一笔 · 效率特辑", "账单进口专栏", "数据之美 · 专栏", "手腕上的预算", "年度人物：你自己"]
        case .comic: return ["拯救月底大作战", "三秒！记好一笔", "账单自动归位！", "柱状图の真相", "预算雷达警戒中", "年度回忆大合集"]
        case .receipt: return ["本月消费小票", "输入一笔 · 打印", "导入清单明细", "每日流水对账单", "预算结余凭条", "年度总账单"]
        default: return ["PLAYER 1 本月战绩", "三秒连击记一笔", "批量导入通关", "每日数据关卡", "预算血条", "年度结算 VICTORY"]
        }
    }
}

struct MarketingPoster: View {
    let index: Int
    let input: MarketingInput
    var template: PosterTemplate = .classic

    private let ink = Color(hex: 0x17335E)
    private let sub = Color(hex: 0x5F7699)

    private var headlineFont: Font {
        switch template {
        case .classic: return .system(size: 36, weight: .black, design: .rounded)
        case .magazine: return .system(size: 38, weight: .black, design: .serif)
        case .comic: return .system(size: 37, weight: .black, design: .rounded)
        case .receipt: return .system(size: 31, weight: .black, design: .monospaced)
        default: return .system(size: 35, weight: .black, design: .rounded)
        }
    }

    private var subFont: Font {
        template == .receipt
            ? .system(size: 14, weight: .semibold, design: .monospaced)
            : .system(size: 16, weight: .semibold, design: .rounded)
    }

    @ViewBuilder private var backdrop: some View {
        switch template {
        case .classic:
            LinearGradient(colors: [Color(hex: 0xFFFFFF), Color(hex: 0xEEFAFF), Color(hex: 0xE3F2FF), Color(hex: 0xF0EAFF)], startPoint: .top, endPoint: .bottom)
            Circle().fill(Color(hex: 0x9BDCFF).opacity(0.45)).frame(width: 300, height: 300).blur(radius: 60).offset(x: 160, y: -110)
            Circle().fill(Color(hex: 0xA9F7E0).opacity(0.40)).frame(width: 240, height: 240).blur(radius: 60).offset(x: -130, y: 240)
            Circle().fill(Color(hex: 0xFFE0B8).opacity(0.42)).frame(width: 230, height: 230).blur(radius: 62).offset(x: 150, y: 280)
        case .magazine:
            LinearGradient(colors: [Color(hex: 0xFFFDF8), Color(hex: 0xF3F8FF), Color(hex: 0xFFF0E4)], startPoint: .top, endPoint: .bottom)
            Circle().fill(Color(hex: 0xFFD45E).opacity(0.34)).frame(width: 320, height: 320).blur(radius: 70).offset(x: 160, y: -120)
        case .comic:
            LinearGradient(colors: [Color(hex: 0xFFF8D6), Color(hex: 0xFFE9F2), Color(hex: 0xE6F7FF)], startPoint: .top, endPoint: .bottom)
            VStack(spacing: 10) {
                ForEach(0..<30, id: \.self) { i in
                    HStack(spacing: 10) {
                        ForEach(0..<12, id: \.self) { j in
                            Circle().fill(Color(hex: 0xFF8FBF).opacity((i + j) % 2 == 0 ? 0.22 : 0.08)).frame(width: 9, height: 9)
                        }
                    }.offset(x: i % 2 == 0 ? 0 : 7)
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        case .receipt:
            Color(hex: 0xFFFCF2)
            VStack(spacing: 0) {
                Color.clear.frame(height: 0)
                Spacer()
            }
        default:
            LinearGradient(colors: [Color(hex: 0xE7E2FF), Color(hex: 0xD8F3FF), Color(hex: 0xFFE6F4)], startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(spacing: 22) {
                ForEach(0..<26, id: \.self) { i in
                    Rectangle().fill(Color(hex: 0x6B5BD6).opacity(0.07)).frame(height: 1)
                }
            }
        }
    }

    @ViewBuilder private var templateHeader: some View {
        switch template {
        case .classic:
            HStack(spacing: 10) {
                MascotOrb(emoji: ["🐳", "⚡️", "📥", "📊", "💧", "📸"][index % 6], size: 46, gradientIndex: index)
                Text("Ledger").font(.system(size: 28, weight: .heavy, design: .rounded)).foregroundStyle(ink)
                Spacer()
                Text("0\(index + 1)/06").font(.system(size: 14, weight: .heavy, design: .rounded)).foregroundStyle(Color(hex: 0x2B93F5))
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Color.white.opacity(0.7), in: Capsule())
            }
        case .magazine:
            VStack(alignment: .leading, spacing: 4) {
                Rectangle().fill(ink).frame(height: 3)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("LEDGER").font(.system(size: 40, weight: .black, design: .serif)).foregroundStyle(ink).kerning(2)
                    Text("MAGAZINE").font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundStyle(sub).kerning(1.5)
                    Spacer()
                    VStack(alignment: .trailing, spacing: 1) {
                        Text("ISSUE 12 · 2026").font(.system(size: 10, weight: .heavy, design: .monospaced)).foregroundStyle(ink)
                        Text("¥0.00 / FREE").font(.system(size: 9, weight: .bold, design: .monospaced)).foregroundStyle(sub)
                    }
                }
                Rectangle().fill(ink).frame(height: 1)
            }
        case .comic:
            HStack(spacing: 8) {
                Text("💥 Ledger COMICS").font(.system(size: 20, weight: .black, design: .rounded)).foregroundStyle(.white)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(ink, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.white, lineWidth: 1.5))
                Spacer()
                Text("No.0\(index + 1)").font(.system(size: 15, weight: .black, design: .rounded)).foregroundStyle(ink)
                    .padding(.horizontal, 9).padding(.vertical, 5).background(Color(hex: 0xFFD45E), in: Capsule())
                    .overlay(Capsule().strokeBorder(ink, lineWidth: 2.5))
            }
        case .receipt:
            VStack(spacing: 5) {
                Text("*** LEDGER MART ***").font(.system(size: 19, weight: .black, design: .monospaced)).foregroundStyle(ink)
                Text("RECEIPT No.0\(index + 1) · 小得盈满便利账单").font(.system(size: 11.5, weight: .bold, design: .monospaced)).foregroundStyle(sub)
                Text(String(repeating: "-", count: 42)).font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundStyle(ink.opacity(0.55)).lineLimit(1)
            }.frame(maxWidth: .infinity)
        default:
            HStack {
                HStack(spacing: 6) {
                    Text("🕹️").font(.system(size: 18))
                    Text("PLAYER 1").font(.system(size: 19, weight: .black, design: .monospaced)).foregroundStyle(ink)
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(Color.white.opacity(0.75), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(ink, lineWidth: 2.5))
                Spacer()
                Text("LV.31  ¥\(Int(input.monthExpense))").font(.system(size: 14, weight: .black, design: .monospaced)).foregroundStyle(Color(hex: 0x5B45D6))
            }
        }
    }

    private var footerLeft: String {
        switch template {
        case .classic: return "本地存储 · 无广告 · 无订阅"
        case .magazine: return "LEDGER MAGAZINE · 生活的每一笔都值得被记录"
        case .comic: return "TO BE CONTINUED… 下个月也要好好记账！"
        case .receipt: return "*** THANK YOU FOR RECORDING ***"
        default: return "VICTORY! 本月通关 · 明年继续升级"
        }
    }

    private var footerRight: String {
        template == .receipt ? "TOTAL 06 ITEMS" : (template == .magazine ? "PAGE 0\(index + 1)" : "iOS 18–27")
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            backdrop

            VStack(alignment: .leading, spacing: 16) {
                templateHeader
                Text(headline).font(headlineFont).foregroundStyle(ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(subline).font(subFont).foregroundStyle(sub)

                content.frame(maxWidth: .infinity, alignment: .leading)
                Spacer(minLength: 0)
                if template == .receipt {
                    Text(String(repeating: "-", count: 42)).font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundStyle(ink.opacity(0.55)).lineLimit(1)
                }
                HStack {
                    Text(footerLeft).font(.system(size: template == .receipt ? 11 : 12.5, weight: .bold, design: template == .receipt ? .monospaced : .rounded)).foregroundStyle(sub).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 4)
                    Text(footerRight).font(.system(size: 12, weight: .heavy, design: template == .receipt ? .monospaced : .rounded)).foregroundStyle(Color(hex: 0x2B93F5))
                }
            }
            .padding(template == .receipt ? 24 : 28)

            if template == .comic {
                Text("POW!").font(.system(size: 22, weight: .black, design: .rounded)).foregroundStyle(.white)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(Color(hex: 0xFF6BA8), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(ink, lineWidth: 3))
                    .rotationEffect(.degrees(-12))
                    .offset(x: 352, y: 104)
            }
            if template == .arcade {
                Text("VICTORY").font(.system(size: 13, weight: .black, design: .monospaced)).foregroundStyle(Color(hex: 0x5B45D6))
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Color(hex: 0xFFE45E), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(ink, lineWidth: 2))
                    .rotationEffect(.degrees(8))
                    .offset(x: 340, y: 116)
            }
        }
        .overlay {
            if template == .arcade {
                RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(ink, lineWidth: 5).padding(12)
            }
            if template == .comic {
                RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(ink, lineWidth: 5).padding(12)
            }
        }
    }

    private var headline: String {
        switch index {
        case 0: return "一屏看清\n这个月还能花多少"
        case 1: return "点几下\n三秒记好一笔"
        case 2: return "微信支付宝账单\n一键智能导入"
        case 3: return "点一下柱子\n看懂每一天"
        case 4: return "预算状况\n抬头就能看见"
        default: return "年度账单\n只属于你的回忆"
        }
    }

    private var subline: String {
        switch index {
        case 0: return "\(input.nickname) · \(input.monthTitle)已花 \(Money.symbol(input.monthExpense))"
        case 1: return "自研键盘支持 + − × ÷，还能一句话记账"
        case 2: return "CSV 自动去重 · 截图 OCR 本地识别"
        case 3: return "预计本月支出、每日明细、分类占比全都有"
        case 4: return "灵动岛 · 锁屏 · 交互小组件 · 控制中心"
        default: return "\(input.yearlyCount) 笔流水 · 支出 \(Money.symbol(input.yearlyExpense))"
        }
    }

    @ViewBuilder private var content: some View {
        switch index {
        case 0: homeMock
        case 1: addMock
        case 2: importMock
        case 3: statsMock
        case 4: widgetMock
        default: yearlyMock
        }
    }

    private var cardShape: RoundedRectangle { RoundedRectangle(cornerRadius: 28, style: .continuous) }

    private var homeMock: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text("\(input.monthTitle)支出 · 本月概览").font(.system(size: 14, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.92))
                Text(Money.symbol(input.monthExpense)).font(.system(size: 44, weight: .heavy, design: .rounded).monospacedDigit()).foregroundStyle(.white).minimumScaleFactor(0.6).lineLimit(1)
                Text("收入 \(Money.symbol(input.monthIncome)) · 预算 \(Money.symbol(input.totalBudget))").font(.system(size: 14, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.94))
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.28))
                        Capsule().fill(.white).frame(width: max(12, geo.size.width * CGFloat(min(1, input.budgetPct))))
                    }
                }.frame(height: 10)
                Text(input.remaining >= 0 ? "预算还剩 \(Money.symbol(input.remaining))，继续加油！" : "本月超支 \(Money.symbol(-input.remaining))，悠着点花～")
                    .font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.95))
            }
            .padding(20).frame(maxWidth: .infinity, alignment: .leading)
            .background(LinearGradient(colors: [Color(hex: 0x6FD3FF), Color(hex: 0x4AAEFF), Color(hex: 0x909BFF)], startPoint: .topLeading, endPoint: .bottomTrailing), in: cardShape)
            .shadow(color: Color(hex: 0x3EA5FF).opacity(0.3), radius: 18, y: 10)

            HStack(spacing: 12) {
                miniCard(title: "净资产", value: Money.symbol(input.netWorth), emoji: "💰", idx: 3)
                miniCard(title: "流水笔数", value: "\(input.txCount)", emoji: "🧾", idx: 1)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("🏆 本月花最多：\(input.topExpenseName)").font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(ink)
                Text("每一笔都算得明明白白，还有俏皮问候和萌宠陪着记账。").font(.system(size: 13, weight: .medium)).foregroundStyle(sub)
            }.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Color.white.opacity(0.72), in: cardShape)
        }
    }

    private func miniCard(title: String, value: String, emoji: String, idx: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(emoji).font(.system(size: 20))
            Text(title).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(sub)
            Text(value).font(.system(size: 18, weight: .heavy, design: .rounded).monospacedDigit()).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(XMColor.funGradients[idx % XMColor.funGradients.count].opacity(0.5), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var addMock: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                ForEach(["午饭 25 微信", "奶茶 12 支付宝", "地铁 4 现金"], id: \.self) { s in
                    Text(s).font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(ink)
                        .padding(.horizontal, 10).padding(.vertical, 8)
                        .background(Color.white.opacity(0.8), in: Capsule())
                }
            }
            VStack(spacing: 12) {
                HStack {
                    Text("支出").font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                        .padding(.horizontal, 16).padding(.vertical, 7).background(Color(hex: 0x3EA5FF), in: Capsule())
                    Spacer()
                    Text("¥ 25").font(.system(size: 40, weight: .heavy, design: .rounded).monospacedDigit()).foregroundStyle(ink)
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 10) {
                    let cats8: [(String, String, Bool)] = [("🍜", "餐饮", true), ("🚌", "交通", false), ("🛍️", "购物", false), ("🧋", "饮品", false),
                                                           ("🎮", "娱乐", false), ("📚", "学习", false), ("🏠", "居住", false), ("✨", "其他", false)]
                    ForEach(0..<cats8.count, id: \.self) { ci in
                        let item = cats8[ci]
                        VStack(spacing: 4) {
                            Text(item.0).font(.system(size: 24))
                            Text(item.1).font(.system(size: 11, weight: .bold, design: .rounded)).foregroundStyle(item.2 ? .white : ink)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 10)
                        .background(item.2 ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0x8AD8FF), Color(hex: 0x5AB8FF)], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Color.white.opacity(0.7)), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                }
                HStack(spacing: 8) {
                    ForEach(["7", "8", "9", "⌫"], id: \.self) { k in
                        Text(k).font(.system(size: 22, weight: .heavy, design: .rounded)).foregroundStyle(ink)
                            .frame(maxWidth: .infinity).padding(.vertical, 10)
                            .background(Color.white.opacity(0.78), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                }
            }
            .padding(18).frame(maxWidth: .infinity)
            .background(Color.white.opacity(0.45), in: cardShape)
            .overlay(cardShape.strokeBorder(.white.opacity(0.8), lineWidth: 1.5))
        }
    }

    private var importMock: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Text("💬").font(.system(size: 24)).frame(width: 44, height: 44).background(Color(hex: 0xA9F7E0), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("微信支付账单.csv").font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(ink)
                    Text("已识别 4 笔 · 跳过退款与不计收支").font(.system(size: 12, weight: .medium)).foregroundStyle(sub)
                }
                Spacer()
                Text("✓ 已去重").font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundStyle(Color(hex: 0x2DBE8C))
                    .padding(.horizontal, 9).padding(.vertical, 5).background(Color(hex: 0xA9F7E0).opacity(0.6), in: Capsule())
            }
            .padding(14).background(Color.white.opacity(0.75), in: RoundedRectangle(cornerRadius: 20, style: .continuous))

            let rows3: [(String, String, String, String)] = [("☕️", "瑞幸咖啡 · 生椰拿铁", "餐饮 · 微信钱包", "−¥9.90"), ("🚕", "滴滴出行 · 打车", "交通 · 微信钱包", "−¥18.50"), ("🧧", "张三 · 微信红包", "红包 · 微信钱包", "+¥50.00")]
            ForEach(0..<rows3.count, id: \.self) { ri in
                let row = rows3[ri]
                HStack(spacing: 10) {
                    Text(row.0).font(.system(size: 22)).frame(width: 40, height: 40).background(Color.white.opacity(0.85), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(row.1).font(.system(size: 14, weight: .bold, design: .rounded)).foregroundStyle(ink)
                        Text(row.2).font(.system(size: 11.5, weight: .medium)).foregroundStyle(sub)
                    }
                    Spacer()
                    Text(row.3).font(.system(size: 15, weight: .heavy, design: .rounded).monospacedDigit()).foregroundStyle(row.3.hasPrefix("+") ? Color(hex: 0x2DBE8C) : ink)
                }
                .padding(12).background(Color.white.opacity(0.62), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            Text("📸 或者选一张支付截图，Vision 在本机离线识别金额").font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(sub)
                .padding(12).frame(maxWidth: .infinity, alignment: .leading).background(Color(hex: 0xFFE0B8).opacity(0.55), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }

    private var statsMock: some View {
        let cats = input.topCategories.isEmpty ? [("餐饮", "🍜", input.monthExpense, "#FFB347")] : input.topCategories
        let maxAmt = max(1, cats.map { $0.amount }.max() ?? 1)
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 10) {
                Text("每日支出 · 点柱子看当天").font(.system(size: 14, weight: .bold, design: .rounded)).foregroundStyle(ink)
                HStack(alignment: .bottom, spacing: 7) {
                    ForEach(0..<14, id: \.self) { i in
                        let h = 20.0 + Double((i * 37 + 13) % 70)
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(i == 9 ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0xFFD45E), Color(hex: 0xFFB07C)], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(LinearGradient(colors: [Color(hex: 0x8AD8FF), Color(hex: 0x5AB8FF)], startPoint: .top, endPoint: .bottom)))
                            .frame(height: h)
                            .frame(maxWidth: .infinity)
                    }
                }.frame(height: 86, alignment: .bottom)
                Text("12月10日 · \(Money.symbol(48.50))").font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundStyle(Color(hex: 0x3EA5FF))
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Color.white.opacity(0.75), in: cardShape)

            VStack(alignment: .leading, spacing: 8) {
                Text("🔮 预计本月支出 \(Money.symbol(input.monthExpense > 0 ? input.monthExpense * 1.12 : 0))").font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundStyle(ink)
                Text("照目前日均节奏，还会不会超预算一眼就知道。").font(.system(size: 12.5, weight: .medium)).foregroundStyle(sub)
            }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading).background(XMColor.funGradients[1].opacity(0.45), in: RoundedRectangle(cornerRadius: 22, style: .continuous))

            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(cats.enumerated()), id: \.offset) { pair in
                    let c = pair.element
                    HStack(spacing: 8) {
                        Text(c.1).font(.system(size: 18))
                        Text(c.0).font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(ink).frame(width: 44, alignment: .leading)
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.6))
                                Capsule().fill(Color(xmHex: c.3)).frame(width: max(10, geo.size.width * CGFloat(c.2 / maxAmt)))
                            }
                        }.frame(height: 9)
                        Text(Money.symbol(c.2)).font(.system(size: 12, weight: .heavy, design: .rounded).monospacedDigit()).foregroundStyle(sub).frame(width: 72, alignment: .trailing)
                    }
                }
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Color.white.opacity(0.72), in: cardShape)
        }
    }

    private var widgetMock: some View {
        VStack(spacing: 14) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Ledger").font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundStyle(Color(hex: 0x3EA5FF))
                    Text("本月支出").font(.system(size: 11, weight: .semibold)).foregroundStyle(sub)
                    Text(Money.symbol(input.monthExpense)).font(.system(size: 21, weight: .heavy, design: .rounded).monospacedDigit()).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.6)
                    ZStack {
                        Circle().stroke(Color(hex: 0x3EA5FF).opacity(0.16), lineWidth: 6)
                        Circle().trim(from: 0, to: CGFloat(min(1, max(0.05, input.budgetPct)))).stroke(Color(hex: 0x3EA5FF), style: StrokeStyle(lineWidth: 6, lineCap: .round)).rotationEffect(.degrees(-90))
                        Text("\(Int(min(999, input.budgetPct * 100)))%").font(.system(size: 10, weight: .heavy, design: .rounded)).foregroundStyle(ink)
                    }.frame(width: 46, height: 46)
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Color.white.opacity(0.85), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                VStack(alignment: .leading, spacing: 8) {
                    Text("预算剩余").font(.system(size: 11, weight: .semibold)).foregroundStyle(sub)
                    Text(Money.symbol(input.remaining)).font(.system(size: 22, weight: .heavy, design: .rounded).monospacedDigit()).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.6)
                    Spacer(minLength: 0)
                    HStack(spacing: 6) {
                        Text("＋ 记一笔").font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundStyle(Color(hex: 0x3EA5FF))
                            .padding(.horizontal, 10).padding(.vertical, 6).background(Color(hex: 0xE2F4FF), in: Capsule())
                        Text("¥15").font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundStyle(sub)
                            .padding(.horizontal, 10).padding(.vertical, 6).background(Color.white, in: Capsule())
                    }
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading).background(XMColor.funGradients[0].opacity(0.4), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            }
            // 灵动岛 mock
            HStack(spacing: 10) {
                Image(systemName: "yensign.circle.fill").foregroundStyle(Color(hex: 0x3EA5FF))
                Text("\(input.monthTitle)已花 \(Money.symbol(input.monthExpense))").font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(.white)
                Spacer()
                Text(input.remaining >= 0 ? "剩 \(Money.symbol(input.remaining))" : "超 \(Money.symbol(-input.remaining))").font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundStyle(Color(hex: 0x9BE0FF))
            }
            .padding(.horizontal, 18).padding(.vertical, 14)
            .background(Color(hex: 0x12233E), in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 1))

            Text("灵动岛展开态 · 锁屏卡片 · 控制中心按钮").font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(sub)
        }
    }

    private var yearlyMock: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text("2026 年度账单").font(.system(size: 14, weight: .bold, design: .rounded)).foregroundStyle(sub)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(Money.symbol(input.yearlyExpense)).font(.system(size: 36, weight: .heavy, design: .rounded).monospacedDigit()).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.6)
                    Text("总支出").font(.system(size: 12, weight: .semibold)).foregroundStyle(sub)
                }
                HStack(spacing: 8) {
                    statChip("收入", Money.symbol(input.yearlyIncome), 1)
                    statChip("笔数", "\(input.yearlyCount)", 3)
                    statChip("最大分类", input.topExpenseName, 4)
                }
            }
            .padding(18).frame(maxWidth: .infinity, alignment: .leading).background(Color.white.opacity(0.78), in: cardShape)

            HStack(spacing: 12) {
                MascotOrb(emoji: "🔐", size: 44, gradientIndex: 2)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Face ID 应用锁").font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundStyle(ink)
                    Text("AES-256 加密备份 · 数据只留在你的 iPhone").font(.system(size: 12, weight: .semibold)).foregroundStyle(sub)
                }
            }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading).background(XMColor.funGradients[2].opacity(0.42), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
    }

    private func statChip(_ title: String, _ value: String, _ idx: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(sub)
            Text(value).font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(.horizontal, 9).padding(.vertical, 7).frame(maxWidth: .infinity, alignment: .leading)
        .background(XMColor.funGradients[idx % XMColor.funGradients.count].opacity(0.45), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
