import SwiftUI
import UIKit

// MARK: - v3.6 报告工作室：PDF 月报 + 每周摘要长图，全部本机生成并可系统分享

struct ReportStudioView: View {
    @Environment(LedgerStore.self) private var store
    @State private var ym = DateKey.currentYM()
    @State private var pdfURL: URL?
    @State private var weeklyURL: URL?
    @State private var weeklyImage: UIImage?
    @State private var errorText: String?
    @State private var busy = false

    private var weekStats: WeekStats { DigestEngine.weekStats(now: Date(), txs: store.data.transactions) }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("报告工作室")
                    heroCard
                    monthCard
                    ReportV38View()
                    weeklyCard
                    if let errorText {
                        Text(errorText).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.red)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(12).glassCard(radius: 18)
                    }
                    otherLinks
                    Text("月报 PDF 与周报长图均在本机用系统 UIKit / ImageRenderer 生成，只写入临时目录，点击分享由系统决定发给谁，不会上传服务器。")
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textTertiary).lineSpacing(2).padding(.horizontal, 4)
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }.scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: ym) { _, _ in pdfURL = nil; errorText = nil }
    }

    private var heroCard: some View {
        HStack(spacing: 12) {
            MascotOrb(emoji: "📑", size: 54, gradientIndex: 1)
            VStack(alignment: .leading, spacing: 3) {
                Text("把账本变成能发出去的报告").font(XMFont.rounded(16, weight: .heavy)).foregroundStyle(.white)
                Text("A4 PDF 月报 · 每周摘要长图 · 一键系统分享")
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.92))
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(XMColor.heroGradient, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.55), lineWidth: 1))
    }

    private var monthCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("📄 PDF 月报").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Button { ym = DateKey.shiftMonth(ym, by: -1); } label: {
                    Image(systemName: "chevron.left").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.blue).frame(width: 32, height: 32)
                        .background(Color.white.opacity(0.62), in: Circle())
                }.buttonStyle(.plain)
                Text(DateKey.monthTitle(ym)).font(XMFont.rounded(14, weight: .heavy)).foregroundStyle(XMColor.textPrimary).frame(minWidth: 82)
                Button { ym = DateKey.shiftMonth(ym, by: 1); } label: {
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.blue).frame(width: 32, height: 32)
                        .background(Color.white.opacity(0.62), in: Circle())
                }.buttonStyle(.plain)
            }
            let st = store.monthStats(ym)
            HStack(spacing: 8) {
                smallStat("支出", Money.symbol(st.expense))
                smallStat("收入", Money.symbol(st.income))
                smallStat("结余", Money.symbol(st.balance))
                smallStat("笔数", "\(st.count)")
            }
            Text("包含：月度概要、预算进度、支出分类 Top 5、本月洞察、投资资产摘要，A4 单页排版，适合打印或发给家人一起复盘。")
                .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
            HStack(spacing: 8) {
                GlassPrimaryButton(pdfURL == nil ? "生成 PDF 月报" : "重新生成 PDF", systemImage: "doc.richtext", tint: XMColor.blue) { makePDF() }
                if let pdfURL {
                    ShareLink(item: pdfURL, subject: Text("\(DateKey.monthTitle(ym)) Ledger 月报"), message: Text("来自 Ledger · 小得盈满的月报")) {
                        Text("分享 PDF").font(XMFont.rounded(14, weight: .bold)).foregroundStyle(.white)
                            .padding(.horizontal, 14).padding(.vertical, 12)
                            .background(XMColor.heroGradient, in: Capsule())
                    }
                }
            }
            if pdfURL != nil {
                Label("PDF 已生成，点「分享 PDF」可保存到文件 / 发给好友", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.green)
            }
        }
        .padding(15).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private func smallStat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
            Text(value).font(XMFont.amount(12.5, weight: .heavy)).foregroundStyle(XMColor.textPrimary).lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(8).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.48), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var weeklyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("🖼️ 每周摘要长图").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Text("\(weekStats.startKey.dropFirst(5)) → \(weekStats.endKey.dropFirst(5))")
                    .font(.system(size: 11.5, weight: .bold)).foregroundStyle(XMColor.textTertiary)
            }
            let delta = weekStats.deltaRatio
            Text("本周支出 \(Money.symbol(weekStats.expense)) · 收入 \(Money.symbol(weekStats.income)) · 较上周 \(delta == 0 ? "持平" : String(format: "%+.0f%%", delta * 100))")
                .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
            Text("周报长图包含 7 天支出柱状图、本周 Top 分类、与上周对比和小鲸鱼点评，适合周末发家庭群 / 朋友圈。")
                .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
            if let img = weeklyImage {
                Image(uiImage: img).resizable().scaledToFit().frame(maxHeight: 360).clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.8), lineWidth: 1))
            }
            HStack(spacing: 8) {
                GlassPrimaryButton(busy ? "生成中…" : "生成本周长图", systemImage: "photo.on.rectangle", tint: XMColor.blue, isEnabled: !busy) { makeWeekly() }
                if let weeklyURL {
                    ShareLink(item: weeklyURL) {
                        Text("分享长图").font(XMFont.rounded(14, weight: .bold)).foregroundStyle(.white)
                            .padding(.horizontal, 14).padding(.vertical, 12)
                            .background(XMColor.heroGradient, in: Capsule())
                    }
                }
            }
        }
        .padding(15).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private var otherLinks: some View {
        VStack(spacing: 8) {
            NavigationLink { InteractiveReportView() } label: {
                linkRow("📰", "互动月报", "翻页月报 + 3 套分享模板")
            }.buttonStyle(.plain)
            NavigationLink { DigestView() } label: {
                linkRow("📊", "周报与环比", "异常消费提醒 + 分类预算建议")
            }.buttonStyle(.plain)
        }
    }

    private func linkRow(_ emoji: String, _ title: String, _ subtitle: String) -> some View {
        HStack(spacing: 10) {
            Text(emoji).font(.system(size: 22)).frame(width: 42, height: 42)
                .background(Color.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(XMFont.rounded(15, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Text(subtitle).font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textTertiary)
        }
        .padding(12).glassCard(radius: 22, interactive: true)
    }

    @MainActor
    private func makePDF() {
        errorText = nil
        let model = MonthlyReportModel.make(store: store, ym: ym)
        let data = ReportPDFService.makeMonthlyPDF(model: model, nickname: store.settings.nickname, investments: store.investments)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(ReportPDFService.fileName(for: ym))
        do {
            try data.write(to: url, options: .atomic)
            pdfURL = url
            Haptics.success()
            store.showToast("PDF 月报已生成", style: .success)
        } catch {
            errorText = "PDF 写入失败：\(error.localizedDescription)"
        }
    }

    @MainActor
    private func makeWeekly() {
        busy = true
        errorText = nil
        defer { busy = false }
        let stats = weekStats
        let topName = store.data.category(stats.topCategoryName)?.name ?? (stats.topCategoryName.isEmpty ? "暂无支出" : stats.topCategoryName)
        let poster = WeeklyDigestPoster(stats: stats, topCategoryName: topName, nickname: store.settings.nickname)
            .environment(\.colorScheme, .light)
        let renderer = ImageRenderer(content: poster)
        renderer.scale = 3
        guard let image = renderer.uiImage, let data = image.pngData() else {
            errorText = "周报长图生成失败，请稍后再试"
            return
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Ledger-周报-\(stats.startKey).png")
        do {
            try data.write(to: url, options: .atomic)
            weeklyImage = image
            weeklyURL = url
            Haptics.success()
            store.showToast("周报长图已生成", style: .success)
        } catch {
            errorText = "周报写入失败：\(error.localizedDescription)"
        }
    }
}

// MARK: - 每周摘要长图（固定 375pt 宽，3x 输出 1125px）

struct WeeklyDigestPoster: View {
    let stats: WeekStats
    let topCategoryName: String
    let nickname: String

    private let dayNames = ["一", "二", "三", "四", "五", "六", "日"]

    var body: some View {
        let maxDay = max(1, stats.dailyExpense.max() ?? 1)
        let deltaText: String = stats.deltaRatio == 0 ? "与上周持平" : "比上周" + (stats.deltaRatio > 0 ? "多花" : "少花") + " \(String(format: "%.0f", abs(stats.deltaRatio) * 100))%"
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Ledger · 每周小结").font(XMFont.rounded(12, weight: .bold)).foregroundStyle(.white.opacity(0.9))
                    Text("\(stats.startKey.dropFirst(5)) – \(stats.endKey.dropFirst(5))").font(XMFont.rounded(23, weight: .heavy)).foregroundStyle(.white)
                }
                Spacer()
                Text("🐳").font(.system(size: 46))
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(XMColor.heroGradient, in: RoundedRectangle(cornerRadius: 24, style: .continuous))

            HStack(spacing: 8) {
                statBox("本周支出", Money.symbol(stats.expense), XMColor.blue)
                statBox("本周收入", Money.symbol(stats.income), XMColor.mint)
                statBox("记账笔数", "\(stats.count)", XMColor.lilac)
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("📅 7 天支出").font(XMFont.rounded(14, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(0..<7, id: \.self) { i in
                        let v = i < stats.dailyExpense.count ? stats.dailyExpense[i] : 0
                        VStack(spacing: 4) {
                            Text(v > 0 ? Money.compact(v) : "").font(.system(size: 8.5, weight: .semibold)).foregroundStyle(XMColor.textTertiary).frame(height: 11)
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(v > 0 ? AnyShapeStyle(XMColor.funGradients[0]) : AnyShapeStyle(XMColor.track))
                                .frame(height: max(5, CGFloat(v / maxDay) * 76))
                            Text(dayNames[i]).font(.system(size: 10, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                        }.frame(maxWidth: .infinity)
                    }
                }
            }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("🏷️ 本周花得最多").font(XMFont.rounded(14, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    Spacer()
                    Text(topCategoryName).font(XMFont.rounded(13, weight: .heavy)).foregroundStyle(XMColor.blue)
                }
                HStack {
                    Text(stats.topCategoryAmount > 0 ? "「\(topCategoryName)」共 \(Money.symbol(stats.topCategoryAmount))" : "本周还没有支出记录")
                        .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                    Spacer()
                    Text(deltaText).font(.system(size: 11.5, weight: .bold)).foregroundStyle(stats.deltaRatio > 0 ? XMColor.orange : XMColor.green)
                        .padding(.horizontal, 9).padding(.vertical, 5).background((stats.deltaRatio > 0 ? XMColor.orange : XMColor.green).opacity(0.12), in: Capsule())
                }
                Text(deltaText.contains("多花") ? "下周试试给 Top 分类设一个预算上限，小鲸鱼帮你盯着 🐳" : "节奏不错！继续保持，小金库正在悄悄变厚 ✨")
                    .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)

            HStack {
                Text("\(nickname) 的 Ledger 周报").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
                Spacer()
                Text("小得盈满 · v3.6").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
            }
            .padding(.horizontal, 4)
        }
        .padding(16)
        .frame(width: 375)
        .background(
            LinearGradient(colors: [Color(red: 0.94, green: 0.98, blue: 1.0), Color(red: 0.86, green: 0.94, blue: 1.0)], startPoint: .top, endPoint: .bottom)
        )
    }

    private func statBox(_ title: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 9.5, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
            Text(value).font(XMFont.amount(14, weight: .heavy)).foregroundStyle(XMColor.textPrimary).lineLimit(1).minimumScaleFactor(0.55)
        }
        .padding(10).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(color.opacity(0.22), lineWidth: 1))
    }
}
