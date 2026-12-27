import SwiftUI

// MARK: - v5.0 报表与导出中心：PDF / HTML / CSV(Excel) / JSON 一键导出与分享

private enum ExportFormatV5: String, CaseIterable, Identifiable {
    case pdf, html, csv, json
    var id: String { rawValue }
    var title: String {
        switch self {
        case .pdf: return "PDF 报表"
        case .html: return "HTML 网页"
        case .csv: return "CSV（Excel）"
        case .json: return "JSON 数据"
        }
    }
    var icon: String {
        switch self {
        case .pdf: return "doc.richtext.fill"
        case .html: return "safari.fill"
        case .csv: return "tablecells.fill"
        case .json: return "curlybraces"
        }
    }
    var ext: String { rawValue }
    var color: Color {
        switch self {
        case .pdf: return XMColor.red
        case .html: return XMColor.orange
        case .csv: return XMColor.green
        case .json: return XMColor.purple
        }
    }
}

private struct ExportedFileV5: Identifiable, Equatable {
    let id = UUID()
    let format: ExportFormatV5
    let url: URL
    let size: Int
    var sizeText: String {
        if size >= 1024 * 1024 { return String(format: "%.1f MB", Double(size) / 1024.0 / 1024.0) }
        if size >= 1024 { return String(format: "%.1f KB", Double(size) / 1024.0) }
        return "\(size) B"
    }
}

struct ReportExportCenterView: View {
    @Environment(LedgerStore.self) private var store
    @State private var kind: ReportPackPeriodKind = .month
    @State private var year = Calendar(identifier: .gregorian).component(.year, from: Date())
    @State private var month = Calendar(identifier: .gregorian).component(.month, from: Date())
    @State private var files: [ExportedFileV5] = []
    @State private var message: String?

    private var ym: String { String(format: "%04d-%02d", year, month) }
    private var summary: ReportPackSummary {
        ReportPackService.summary(data: store.data, kind: kind, ym: ym, year: year,
                                  nickname: store.data.settings.nickname)
    }

    var body: some View {
        let s = summary
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("报表导出中心")
                    periodCard
                    previewCard(s)
                    exportCard(s)
                    if !files.isEmpty { filesCard }
                    noteCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var periodCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "选择报表周期", trailingText: kind == .month ? ym : "\(String(year)) 年")
            GlassSegmented(options: ReportPackPeriodKind.allCases.map { ($0, $0.title) }, selection: $kind)
            HStack(spacing: 12) {
                stepButton("chevron.left") {
                    if kind == .month {
                        month -= 1
                        if month < 1 { month = 12; year -= 1 }
                    } else { year -= 1 }
                }
                VStack(spacing: 2) {
                    Text(kind == .month ? "\(String(year)) 年 \(month) 月" : "\(String(year)) 年度")
                        .font(XMFont.rounded(20, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                    Text("共 \(summary.txCount) 笔交易").font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                }
                .frame(maxWidth: .infinity)
                stepButton("chevron.right") {
                    if kind == .month {
                        month += 1
                        if month > 12 { month = 1; year += 1 }
                    } else { year += 1 }
                }
            }
            .padding(10).background(Color.white.opacity(0.5), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func stepButton(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 14, weight: .heavy)).foregroundStyle(XMColor.blue)
                .frame(width: 40, height: 40).background(Color.white.opacity(0.8), in: Circle())
        }
        .buttonStyle(.plain)
    }

    private func previewCard(_ s: ReportPackSummary) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "报表预览", trailingText: s.periodLabel)
            HStack(spacing: 8) {
                statBox("收入", Money.symbol(s.income), XMColor.green)
                statBox("支出", Money.symbol(s.expense), XMColor.red)
                statBox("结余", Money.symbol(s.net), XMColor.blue)
            }
            HStack(spacing: 8) {
                statBox("储蓄率", "\(Int((s.savingsRate * 100).rounded()))%", XMColor.teal)
                statBox("最大单笔", Money.symbol(s.maxExpense), XMColor.orange)
                statBox("支出最多", s.topCategoryName, XMColor.purple)
            }
            if s.categories.isEmpty {
                Text("本期暂无支出记录，导出文件仍会生成报表框架。").font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            } else {
                ForEach(s.categories.prefix(5)) { c in
                    HStack(spacing: 8) {
                        Text(c.icon).font(.system(size: 15))
                        Text(c.name).font(XMFont.rounded(13, weight: .semibold)).foregroundStyle(XMColor.textPrimary).frame(width: 64, alignment: .leading)
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.6))
                                Capsule().fill(Color(xmHex: c.colorHex)).frame(width: max(4, geo.size.width * CGFloat(min(1, max(0.02, c.share)))))
                            }
                        }
                        .frame(height: 8)
                        Text(Money.symbol(c.amount)).font(XMFont.amount(12, weight: .bold)).foregroundStyle(XMColor.textPrimary).frame(width: 72, alignment: .trailing)
                    }
                }
            }
            if !s.topItems.isEmpty {
                Divider().opacity(0.4)
                Text("TOP 支出").font(.system(size: 11.5, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                ForEach(s.topItems.prefix(4)) { item in
                    HStack(spacing: 8) {
                        Text(item.category.components(separatedBy: " ").first ?? "✨").font(.system(size: 14))
                        Text(item.note.isEmpty ? "未备注消费" : item.note).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                        Spacer()
                        Text(item.date).font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textTertiary)
                        Text(Money.symbol(item.amount)).font(XMFont.amount(12.5, weight: .bold)).foregroundStyle(XMColor.red)
                    }
                }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func exportCard(_ s: ReportPackSummary) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "导出格式", trailingText: "本地生成 · 不上传")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(ExportFormatV5.allCases) { fmt in
                    Button {
                        generate(fmt, summary: s)
                    } label: {
                        HStack(spacing: 9) {
                            Image(systemName: fmt.icon).font(.system(size: 16, weight: .bold)).foregroundStyle(fmt.color)
                                .frame(width: 34, height: 34).background(fmt.color.opacity(0.14), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                            Text(fmt.title).font(XMFont.rounded(13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                            Spacer(minLength: 0)
                        }
                        .padding(10)
                        .background(Color.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            GlassPrimaryButton("一键生成全部 4 种格式", systemImage: "square.and.arrow.up.on.square.fill", isEnabled: true) {
                for fmt in ExportFormatV5.allCases { generate(fmt, summary: s) }
                store.showToast("已生成 4 份报表文件", style: .success)
                Haptics.success()
            }
            if let message {
                Text(message).font(.system(size: 12, weight: .semibold)).foregroundStyle(XMColor.green)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var filesCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "已生成文件", trailingText: "\(files.count) 份")
            ForEach(files) { file in
                HStack(spacing: 10) {
                    Image(systemName: file.format.icon).font(.system(size: 17, weight: .bold)).foregroundStyle(file.format.color)
                        .frame(width: 36, height: 36).background(file.format.color.opacity(0.14), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(file.url.lastPathComponent).font(.system(size: 12.5, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                        Text("\(file.format.title) · \(file.sizeText)").font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                    }
                    Spacer()
                    ShareLink(item: file.url) {
                        Label("分享", systemImage: "square.and.arrow.up")
                            .font(.system(size: 12.5, weight: .bold)).foregroundStyle(.white)
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(XMColor.heroGradient, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                if file.id != files.last?.id { Divider().opacity(0.3) }
            }
            Button {
                files = []
                message = nil
            } label: {
                Text("清空文件列表").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
            }
            .buttonStyle(.plain)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var noteCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "说明", trailingText: "隐私优先")
            Label("所有报表都在本机生成，保存在临时目录，可隔空投送 / 微信 / 邮件分享，不会上传服务器。", systemImage: "lock.shield.fill")
            Label("HTML 报表可直接在浏览器打开并「打印为 PDF」；CSV 带 UTF-8 BOM，可直接用 Excel / Numbers 打开。", systemImage: "info.circle.fill")
            Label("PDF 为 A4 竖版排版，包含收支概览、分类占比与最近 60 笔明细。", systemImage: "doc.richtext.fill")
        }
        .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func statBox(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            Text(value).font(XMFont.amount(14, weight: .bold)).foregroundStyle(color).minimumScaleFactor(0.55).lineLimit(1)
        }
        .padding(9).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func generate(_ fmt: ExportFormatV5, summary s: ReportPackSummary) {
        let base = kind == .month ? "Ledger-\(ym)-report" : "Ledger-\(String(year))-annual-report"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(base + "." + fmt.ext)
        let data: Data?
        switch fmt {
        case .pdf:
            data = ReportPackService.pdf(summary: s)
        case .html:
            data = ReportPackService.html(summary: s, nickname: store.data.settings.nickname).data(using: .utf8)
        case .csv:
            data = ReportPackService.csv(summary: s).data(using: .utf8)
        case .json:
            data = ReportPackService.json(summary: s)
        }
        guard let data else {
            message = "❌ 生成 \(fmt.title) 失败"
            return
        }
        do {
            try data.write(to: url, options: .atomic)
            files.removeAll { $0.format == fmt }
            files.insert(ExportedFileV5(format: fmt, url: url, size: data.count), at: 0)
            message = "✅ 已生成 \(fmt.title)（\(url.lastPathComponent)）"
            Haptics.tap()
        } catch {
            message = "❌ 写入文件失败：\(error.localizedDescription)"
        }
    }
}