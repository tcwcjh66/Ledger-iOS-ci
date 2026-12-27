import SwiftUI
import UniformTypeIdentifiers

// MARK: - v3.6 数据搬家中心：钱迹 / 一木 / iCost / 随手记 / 通用 CSV 列映射、预检、导入、撤销

struct DataMigrationView: View {
    @Environment(LedgerStore.self) private var store
    @State private var source: MigrationSource = .generic
    @State private var csvText = ""
    @State private var preview: MigrationPreview?
    @State private var showFileImporter = false
    @State private var importMessage: String?
    @State private var errorMessage: String?
    @State private var didAutoLoad = false

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("数据搬家中心")
                    introCard
                    sourceCard
                    csvCard
                    if let preview { previewSection(preview) }
                    if let importMessage { resultCard(importMessage, isError: false) }
                    if let errorMessage { resultCard(errorMessage, isError: true) }
                    tipsCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }.scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.commaSeparatedText, .plainText, .text]) { result in
            handleFileResult(result)
        }
        .onAppear {
            guard !didAutoLoad else { return }
            didAutoLoad = true
            csvText = MigrationEngine.sampleCSV(source)
        }
    }

    private var introCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("📦").font(.system(size: 22))
                Text("把别的记账 App 的账单搬进来").font(XMFont.rounded(15, weight: .bold)).foregroundStyle(.white)
            }
            Text("先在原 App 导出 CSV → 粘贴或选择文件 → 自动识别列 → 预检 → 一键导入。重复账单会自动跳过，导错了还能一键撤销。")
                .font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.92)).lineSpacing(2)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(XMColor.heroGradient, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.55), lineWidth: 1))
    }

    private var sourceCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("1️⃣ 选择来源 App").font(XMFont.rounded(15, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Text("会自动识别 App 名").font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textTertiary)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(MigrationSource.allCases, id: \.rawValue) { s in
                        Button { selectSource(s) } label: {
                            HStack(spacing: 5) {
                                Text(s.emoji).font(.system(size: 14))
                                Text(s.title).font(XMFont.rounded(12.5, weight: .bold)).foregroundStyle(source == s ? .white : XMColor.textPrimary)
                            }
                            .padding(.horizontal, 11).padding(.vertical, 8)
                            .background(source == s ? AnyShapeStyle(XMColor.heroGradient) : AnyShapeStyle(Color.white.opacity(0.6)), in: Capsule())
                        }.buttonStyle(.plain)
                    }
                }
            }
            Text(source.hint).font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var csvCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("2️⃣ CSV 内容").font(XMFont.rounded(15, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Button("载入示例") { selectSource(source) }
                    .font(.system(size: 11.5, weight: .bold)).foregroundStyle(XMColor.blue)
                Button("选择文件") { showFileImporter = true }
                    .font(.system(size: 11.5, weight: .bold)).foregroundStyle(XMColor.blue)
            }
            TextEditor(text: $csvText)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(XMColor.textPrimary)
                .scrollContentBackground(.hidden)
                .frame(height: 170)
                .padding(8)
                .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.75), lineWidth: 1))
                .onChange(of: csvText) { _, _ in preview = nil; importMessage = nil; errorMessage = nil }
            GlassPrimaryButton("预检 CSV（不写入账本）", systemImage: "checklist", tint: XMColor.blue) { runPreview() }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func previewSection(_ p: MigrationPreview) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("3️⃣ 预检结果").font(XMFont.rounded(15, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Text("共 \(p.totalRows) 行 · 可导入 \(p.drafts.count) · 跳过 \(p.skippedRows)")
                    .font(.system(size: 11.5, weight: .bold)).foregroundStyle(p.drafts.isEmpty ? XMColor.orange : XMColor.blue)
            }
            if !p.headers.isEmpty {
                Text("识别到的列：" + p.headers.enumerated().map { "\($0.offset + 1).\($0.element)" }.joined(separator: "  "))
                    .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
                mappingGrid(p)
            }
            if !p.errors.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Text("⚠️ 没识别的行（不会偷偷导入）").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.orange)
                    ForEach(Array(p.errors.prefix(5).enumerated()), id: \.offset) { _, e in
                        Text("· \(e)").font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(2)
                    }
                    if p.errors.count > 5 { Text("… 还有 \(p.errors.count - 5) 条").font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textTertiary) }
                }
                .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                .background(XMColor.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            if !p.drafts.isEmpty {
                VStack(spacing: 6) {
                    ForEach(Array(p.drafts.prefix(6).enumerated()), id: \.offset) { _, d in
                        HStack(spacing: 8) {
                            Text(d.type == .income ? "💰" : "🧾").font(.system(size: 16))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(d.note.isEmpty ? (store.data.category(d.categoryId)?.name ?? "未分类") : d.note)
                                    .font(XMFont.rounded(13, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                                Text("\(DateKey.dayLabel(DateKey.key(from: d.date))) · \(store.data.category(d.categoryId)?.name ?? "未分类") · \(store.accounts.first { $0.id == d.accountId }?.name ?? "账户")")
                                    .font(.system(size: 10.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(1)
                            }
                            Spacer()
                            Text((d.type == .income ? "+" : "−") + Money.symbol(d.amount))
                                .font(XMFont.amount(13, weight: .heavy)).foregroundStyle(d.type == .income ? XMColor.green : XMColor.textPrimary)
                        }
                        .padding(9).background(Color.white.opacity(0.45), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    if p.drafts.count > 6 {
                        Text("… 还有 \(p.drafts.count - 6) 笔，导入时会全部计入")
                            .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textTertiary)
                    }
                }
            }
            GlassPrimaryButton("导入 \(p.drafts.count) 笔到 Ledger", systemImage: "arrow.down.doc.fill", tint: XMColor.blue, isEnabled: !p.drafts.isEmpty) {
                let result = store.importMigration(p)
                if let err = result.error { errorMessage = err; importMessage = nil }
                else if result.added > 0 {
                    importMessage = "导入成功：新增 \(result.added) 笔，跳过 \(result.skipped) 笔（重复 / 无效）。不满意可以下方一键撤销。"
                    errorMessage = nil
                    preview = store.migrationPreview(text: csvText, source: p.source, mapping: p.mapping)
                } else {
                    importMessage = "没有新增：\(result.skipped) 笔被跳过（大多是已经存在或无效的行）。"
                    errorMessage = nil
                }
            }
            if !store.lastMigrationIDs.isEmpty {
                GlassSecondaryButton("↩️ 撤销上次搬家导入（\(store.lastMigrationIDs.count) 笔）", systemImage: "arrow.uturn.backward", tint: XMColor.red) {
                    if let err = store.undoLastMigration() { errorMessage = err } else {
                        importMessage = "已撤销上次导入的 \(store.lastMigrationIDs.count) 笔账单。"
                        preview = nil
                    }
                }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func mappingGrid(_ p: MigrationPreview) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("列映射（识别不对可以手动改）").font(.system(size: 11.5, weight: .bold)).foregroundStyle(XMColor.textSecondary)
            let headers = p.headers
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                mappingMenu("日期", selection: Binding(get: { p.mapping.dateColumn }, set: { setMap(p.mapping, date: $0) }), headers: headers, optional: false)
                mappingMenu("金额", selection: Binding(get: { p.mapping.amountColumn }, set: { setMap(p.mapping, amount: $0) }), headers: headers, optional: false)
                mappingMenu("收支", selection: Binding(get: { p.mapping.typeColumn }, set: { setMap(p.mapping, type: $0) }), headers: headers, optional: true)
                mappingMenu("备注", selection: Binding(get: { p.mapping.noteColumn }, set: { setMap(p.mapping, note: $0) }), headers: headers, optional: true)
                mappingMenu("分类", selection: Binding(get: { p.mapping.categoryColumn }, set: { setMap(p.mapping, category: $0) }), headers: headers, optional: true)
                mappingMenu("账户", selection: Binding(get: { p.mapping.accountColumn }, set: { setMap(p.mapping, account: $0) }), headers: headers, optional: true)
            }
        }
    }

    private func mappingMenu(_ title: String, selection: Binding<Int?>, headers: [String], optional: Bool) -> some View {
        let selected = selection.wrappedValue
        let label = selected.flatMap { $0 >= 0 && $0 < headers.count ? headers[$0] : nil } ?? (optional ? "不导入" : "未选择")
        return Menu {
            if optional { Button("不导入") { selection.wrappedValue = nil } }
            ForEach(Array(headers.enumerated()), id: \.offset) { idx, h in
                Button("\(idx + 1). \(h.isEmpty ? "未命名列" : h)") { selection.wrappedValue = idx }
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 9.5, weight: .bold)).foregroundStyle(XMColor.textTertiary)
                HStack(spacing: 3) {
                    Text(label).font(.system(size: 11.5, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                    Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold)).foregroundStyle(XMColor.textTertiary)
                }
            }
            .padding(.horizontal, 9).padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private var tipsCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("💡 导出小贴士").font(XMFont.rounded(14, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            Text("· 支付宝 / 微信账单可导出为 CSV 后选「通用 CSV」；日期、金额、备注至少要有日期和金额两列\n· 金额列带「−」或收支列写「支出」都识别为支出；金额太离谱或日期不存在的行会被跳过并列在预检里\n· 导入前建议先点「自动备份」留一份当前账本，导入后不满意也可以直接撤销")
                .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(3)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func resultCard(_ text: String, isError: Bool) -> some View {
        HStack(spacing: 8) {
            Text(isError ? "⚠️" : "✅").font(.system(size: 18))
            Text(text).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(isError ? XMColor.red : XMColor.textPrimary).lineSpacing(2)
            Spacer()
        }
        .padding(12).glassCard(radius: 20)
    }

    private func selectSource(_ s: MigrationSource) {
        source = s
        csvText = MigrationEngine.sampleCSV(s)
        preview = nil; importMessage = nil; errorMessage = nil
    }

    private func runPreview() {
        let detected = MigrationEngine.detectSource(csv: csvText)
        if detected != .generic { source = detected }
        let p = store.migrationPreview(text: csvText, source: source)
        preview = p
        importMessage = nil; errorMessage = nil
        if p.drafts.isEmpty, let first = p.errors.first { errorMessage = first }
    }

    private func setMap(_ old: MigrationMapping, date: Int? = nil, amount: Int? = nil, type: Int?? = nil, note: Int?? = nil, category: Int?? = nil, account: Int?? = nil) {
        var m = old
        if let date { m.dateColumn = date }
        if let amount { m.amountColumn = amount }
        if let type { m.typeColumn = type }
        if let note { m.noteColumn = note }
        if let category { m.categoryColumn = category }
        if let account { m.accountColumn = account }
        let p = store.migrationPreview(text: csvText, source: source, mapping: m)
        preview = p
    }

    private func handleFileResult(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let err):
            errorMessage = "选择文件失败：\(err.localizedDescription)"
        case .success(let url):
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            if let raw = try? Data(contentsOf: url), let text = String(data: raw, encoding: .utf8) ?? String(data: raw, encoding: .unicode) {
                csvText = text
                let detected = MigrationEngine.detectSource(csv: text)
                if detected != .generic { source = detected }
                DispatchQueue.main.async { runPreview() }
            } else {
                errorMessage = "文件读取失败：请确认是 UTF-8 编码的 CSV / 文本文件"
            }
        }
    }
}
