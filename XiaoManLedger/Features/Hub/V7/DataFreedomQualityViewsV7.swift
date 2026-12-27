import SwiftUI
import UIKit

// MARK: - v7.0 数据自由 2.0

struct DataFreedomV7View: View {
    @Environment(LedgerStore.self) private var store
    @State private var source: DataFreedomSourceV7 = .alipay
    @State private var text = ""
    @State private var outcome: DataFreedomOutcomeV7?
    @State private var importedNote: String?
    @State private var snapshots: [SnapshotV7] = []
    @State private var snapLabel = ""
    @State private var oldId = ""
    @State private var newId = ""
    @State private var diff: SnapshotDiffV7?
    @State private var diffNote = ""
    @State private var pendingRestore: SnapshotV7?
    @State private var shareItems: [Any] = []
    @State private var showShare = false

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("数据自由 2.0")
                    V7Intro(emoji: "🕊️", title: "数据自由 2.0",
                            message: "导入微信 / 支付宝 / 钱迹 / 一木 / iCost / 随手记 / 鲨鱼账单；导出标准 .ledger 与多表 CSV；版本化快照支持差异对比与一键恢复。",
                            gradientIndex: 1)
                    importCard
                    if let outcome { outcomeCard(outcome) }
                    exportCard
                    snapshotCard
                    if let diff { diffCard(diff) }
                    tipCard
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            snapshots = DataFreedomV7.loadSnapshots()
            if oldId.isEmpty, let last = snapshots.last { oldId = last.id }
            if newId.isEmpty, let first = snapshots.first { newId = first.id }
        }
        .sheet(isPresented: $showShare) {
            ActivityViewV7(items: shareItems)
        }
        .confirmationDialog("恢复快照会覆盖当前账本数据", isPresented: Binding(get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } }), titleVisibility: .visible) {
            Button("恢复此快照", role: .destructive) { restorePending() }
            Button("取消", role: .cancel) { pendingRestore = nil }
        } message: {
            Text(pendingRestore.map { "将把账本恢复到「\($0.label)」（\(txCountText($0.txCount))，净资产 \(Money.symbol($0.netWorth))）。建议先给当前数据拍一个快照。" } ?? "")
        }
    }

    private var importCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "① 导入外部账本", trailingText: "本机解析")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(DataFreedomSourceV7.importableCases) { s in
                            V6ChipButton(title: s.title, emoji: s.emoji, isSelected: source == s, tint: XMColor.blue) {
                                source = s
                                outcome = nil
                                importedNote = nil
                            }
                        }
                    }
                    .padding(.horizontal, 2)
                }
                Text(source.detail)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(XMColor.textSecondary)
                V7TextEditor(placeholder: placeholder, text: $text, minHeight: 140)
                HStack(spacing: 8) {
                    V7ActionChip(title: "粘贴文本", emoji: "📋", tint: XMColor.teal) {
                        if let s = UIPasteboard.general.string, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            text = s
                            outcome = nil
                            importedNote = nil
                        } else {
                            store.showToast("剪贴板里没有文本，已填入示例内容", style: .info)
                            text = sampleText
                        }
                    }
                    V7ActionChip(title: "填入示例", emoji: "✨", tint: XMColor.orange) {
                        text = sampleText
                        outcome = nil
                        importedNote = nil
                    }
                    V7ActionChip(title: "清空", emoji: "🧹", tint: XMColor.gray) {
                        text = ""
                        outcome = nil
                        importedNote = nil
                    }
                    Spacer(minLength: 0)
                }
                GlassPrimaryButton("解析并预览", systemImage: "arrow.down.doc.fill", isEnabled: !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                    let result = DataFreedomV7.parseImport(source: source, text: text, data: store.data)
                    outcome = result
                    importedNote = nil
                    if result.drafts.isEmpty {
                        store.showToast(result.warnings.first ?? "没有可导入的流水", style: .warning)
                    } else {
                        Haptics.soft()
                    }
                }
            }
        }
    }

    private func outcomeCard(_ o: DataFreedomOutcomeV7) -> some View {
        V7Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "② 解析预览", trailingText: "\(o.source.emoji) \(o.source.title)")
                V6InfoBanner(icon: o.isEmpty ? "⚠️" : "📥", title: o.isEmpty ? "没有可导入流水" : "可导入 \(o.drafts.count) 笔",
                             message: o.summary, color: o.isEmpty ? XMColor.orange : XMColor.blue)
                if !o.warnings.isEmpty {
                    ForEach(Array(o.warnings.prefix(4).enumerated()), id: \.offset) { _, w in
                        Text("• \(w)").font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.orange).fixedSize(horizontal: false, vertical: true)
                    }
                }
                if !o.drafts.isEmpty {
                    ForEach(Array(o.drafts.prefix(12).enumerated()), id: \.offset) { _, d in
                        HStack(spacing: 8) {
                            Text(d.type == .income ? "📈" : "📉")
                            VStack(alignment: .leading, spacing: 2) {
                                Text(d.note.isEmpty ? "未命名流水" : d.note)
                                    .font(XMFont.rounded(13, weight: .semibold))
                                    .foregroundStyle(XMColor.textPrimary)
                                    .lineLimit(1)
                                Text("\(DateKey.key(from: d.date)) · \(store.data.categoryName(d.categoryId))")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(XMColor.textTertiary)
                            }
                            Spacer()
                            Text((d.type == .income ? "+" : "−") + Money.symbol(d.amount))
                                .font(XMFont.amount(13, weight: .bold))
                                .foregroundStyle(d.type == .income ? XMColor.green : XMColor.textPrimary)
                        }
                        .padding(9)
                        .background(Color.white.opacity(0.44), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    if o.drafts.count > 12 {
                        Text("仅预览前 12 笔，导入时会处理全部 \(o.drafts.count) 笔。")
                            .font(.system(size: 11.2, weight: .medium)).foregroundStyle(XMColor.textTertiary)
                    }
                    if let importedNote {
                        V6InfoBanner(icon: "✅", title: "导入完成", message: importedNote, color: XMColor.green)
                    } else {
                        GlassPrimaryButton("全部导入 \(o.drafts.count) 笔", systemImage: "square.and.arrow.down.fill") {
                            let res = store.importTransactions(o.drafts)
                            if res.added > 0 {
                                Haptics.success()
                                importedNote = "已导入 \(res.added) 笔，跳过 \(res.skipped) 笔（重复或无效）。"
                                store.showToast("已从\(o.source.title)导入 \(res.added) 笔", style: .success)
                            } else {
                                importedNote = "没有新增流水，可能已全部存在或分类不可用。"
                            }
                        }
                    }
                }
            }
        }
    }

    private var exportCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "③ 导出与标准格式", trailingText: "随时带走")
                HStack(spacing: 8) {
                    V6MetricBox(title: "当前流水", value: "\(store.data.transactions.count)", tint: XMColor.blue, caption: "笔")
                    V6MetricBox(title: "账本", value: "\(store.books.count)", tint: XMColor.teal, caption: "本机")
                    V6MetricBox(title: "可花账户", value: "\(store.spendableAccounts.count)", tint: XMColor.purple, caption: "导出余额")
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        V7ActionChip(title: "导出标准 .ledger", emoji: "🧊", tint: XMColor.blue) { exportLedgerFile() }
                        V7ActionChip(title: "导出多表 CSV", emoji: "📊", tint: XMColor.teal) { exportCSVFile() }
                        V7ActionChip(title: "复制账本 JSON", emoji: "📋", tint: XMColor.purple) {
                            let json = store.exportJSONString()
                            UIPasteboard.general.string = json
                            Haptics.soft()
                            store.showToast("已复制完整账本 JSON（\(json.count) 字符）", style: .success)
                        }
                        V7ActionChip(title: "复制 CSV 文本", emoji: "📄", tint: XMColor.orange) {
                            UIPasteboard.general.string = store.exportCSV()
                            Haptics.soft()
                            store.showToast("已复制 CSV 文本，可粘贴到 Excel / Numbers", style: .success)
                        }
                    }
                }
                Text("导出文件通过系统分享面板保存到文件 App、AirDrop 给其他设备或发给朋友；.ledger 为标准格式，可完整再导入，CSV 多表包含 transactions / accounts / categories / goals / recurring / summary。")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(XMColor.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var snapshotCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "④ 版本化快照", trailingText: "最多保留 12 份")
                HStack(spacing: 8) {
                    TextField("快照标签，如：双十二前", text: $snapLabel)
                        .font(.system(size: 12.5, weight: .medium))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.58), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.72), lineWidth: 0.8))
                    V7ActionChip(title: "拍快照", emoji: "📸", tint: XMColor.blue) {
                        takeSnapshot()
                    }
                }
                if snapshots.isEmpty {
                    V7EmptyState(emoji: "📸", title: "还没有快照", message: "先拍一份快照，之后每次大额修改都能对比差异或一键回滚。")
                } else {
                    if snapshots.count >= 2 {
                        HStack(spacing: 8) {
                            V6Tag(text: "旧：" + (snapshots.first(where: { $0.id == oldId })?.label ?? "未选"), color: XMColor.orange, emoji: "🕰️")
                            V6Tag(text: "新：" + (snapshots.first(where: { $0.id == newId })?.label ?? "未选"), color: XMColor.blue, emoji: "🆕")
                        }
                        GlassPrimaryButton("对比两份快照", systemImage: "arrow.left.and.right.circle.fill", isEnabled: oldId != newId && !oldId.isEmpty && !newId.isEmpty) {
                            compareSnapshots()
                        }
                    }
                    ForEach(snapshots) { snap in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .top, spacing: 8) {
                                Text("📸").font(.system(size: 20))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(snap.label)
                                        .font(XMFont.rounded(13.5, weight: .bold))
                                        .foregroundStyle(XMColor.textPrimary)
                                        .lineLimit(2)
                                    Text("\(dateTime(snap.createdAt)) · \(txCountText(snap.txCount)) · 净资产 \(Money.symbol(snap.netWorth))")
                                        .font(.system(size: 11.2, weight: .medium))
                                        .foregroundStyle(XMColor.textSecondary)
                                }
                                Spacer(minLength: 0)
                            }
                            HStack(spacing: 7) {
                                V7ActionChip(title: oldId == snap.id ? "旧快照 ✓" : "设为旧", emoji: "🕰️", tint: XMColor.orange) { oldId = snap.id; diff = nil }
                                V7ActionChip(title: newId == snap.id ? "新快照 ✓" : "设为新", emoji: "🆕", tint: XMColor.blue) { newId = snap.id; diff = nil }
                                V7ActionChip(title: "恢复", emoji: "↩️", tint: XMColor.purple) { pendingRestore = snap }
                                Spacer(minLength: 0)
                            }
                        }
                        .padding(10)
                        .background(Color.white.opacity(0.44), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.66), lineWidth: 0.7))
                    }
                }
                if !diffNote.isEmpty {
                    Text(diffNote).font(.system(size: 11.8, weight: .semibold)).foregroundStyle(XMColor.orange)
                }
            }
        }
    }

    private func diffCard(_ d: SnapshotDiffV7) -> some View {
        V7Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "⑤ 快照差异", trailingText: d.hasChange ? "有变化" : "一致")
                HStack(spacing: 8) {
                    V6MetricBox(title: "新增", value: "+\(d.added)", tint: XMColor.green, caption: "笔")
                    V6MetricBox(title: "删除", value: "−\(d.removed)", tint: XMColor.red, caption: "笔")
                    V6MetricBox(title: "修改", value: "\(d.modified)", tint: XMColor.orange, caption: "笔")
                }
                V6InfoBanner(icon: d.hasChange ? "🔍" : "✅", title: "差异摘要", message: d.summary,
                             color: d.hasChange ? XMColor.blue : XMColor.green)
                V7ShareButton(title: "分享差异摘要", emoji: "📤", text: "📸 Ledger 快照差异\n" + d.summary + "\n" + d.lines.joined(separator: "\n"))
                ForEach(Array(d.lines.enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(XMColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var tipCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "数据自由 2.0 提示")
                V7TipRow(index: "1", text: "支付宝 / 微信账单解析后会自动去重；钱迹 / 一木 / iCost / 随手记 / 鲨鱼按各自表头映射，通用 CSV 至少要有日期、金额列。")
                V7TipRow(index: "2", text: "标准 .ledger 再导入时会导入流水并按当前账本账户 / 分类映射；快照恢复则是整份账本完整覆盖，适合跨设备迁移。")
                V7TipRow(index: "3", text: "所有解析、导出与快照都在本机完成，不上传云端。")
            }
        }
    }

    private var placeholder: String {
        switch source {
        case .ledger: return "粘贴 .ledger 标准文件文本（也可以从下方「导出标准 .ledger」生成后再粘回测试）…"
        case .alipay, .wechat: return "粘贴支付宝 / 微信支付账单 CSV 文本，或点「填入示例」…"
        case .qianji, .yimu, .icost, .suishouji: return "粘贴 \(source.title) 导出的 CSV 文本，或点「填入示例」…"
        case .shark, .generic: return "粘贴含日期、金额、备注列的 CSV 文本，或点「填入示例」…"
        }
    }

    private var sampleText: String {
        switch source {
        case .alipay, .wechat: return ReconcileV7.sampleCSV
        case .ledger:
            guard let data = DataFreedomV7.exportLedger(data: store.data), let str = String(data: data, encoding: .utf8) else { return "" }
            return str
        case .qianji: return MigrationEngine.sampleCSV(.qianji)
        case .yimu: return MigrationEngine.sampleCSV(.yimu)
        case .icost: return MigrationEngine.sampleCSV(.icost)
        case .suishouji: return MigrationEngine.sampleCSV(.suishouji)
        case .shark, .generic: return MigrationEngine.sampleCSV(.generic)
        }
    }

    private func exportLedgerFile() {
        guard let data = DataFreedomV7.exportLedger(data: store.data) else {
            store.showToast("生成 .ledger 失败", style: .warning)
            return
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Ledger-v7-export.ledger")
        do {
            try data.write(to: url, options: .atomic)
            shareItems = [url]
            showShare = true
            Haptics.soft()
        } catch {
            store.showToast("写入导出文件失败：\(error.localizedDescription)", style: .warning)
        }
    }

    private func exportCSVFile() {
        guard let data = DataFreedomV7.exportExcelCSVData(data: store.data) else {
            store.showToast("生成 CSV 失败", style: .warning)
            return
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Ledger-v7-multisheet.csv")
        do {
            try data.write(to: url, options: .atomic)
            shareItems = [url]
            showShare = true
            Haptics.soft()
        } catch {
            store.showToast("写入 CSV 文件失败：\(error.localizedDescription)", style: .warning)
        }
    }

    private func takeSnapshot() {
        guard DataFreedomV7.makeSnapshot(label: snapLabel, data: store.data) != nil else {
            store.showToast("快照生成失败", style: .warning)
            return
        }
        snapLabel = ""
        snapshots = DataFreedomV7.loadSnapshots()
        if newId.isEmpty, let first = snapshots.first { newId = first.id }
        if oldId.isEmpty, let last = snapshots.last { oldId = last.id }
        Haptics.success()
        store.showToast("快照已保存（共 \(snapshots.count) 份）", style: .success)
    }

    private func compareSnapshots() {
        guard let old = snapshots.first(where: { $0.id == oldId }), let new = snapshots.first(where: { $0.id == newId }) else {
            diffNote = "请先选择两份快照。"
            return
        }
        guard old.id != new.id else {
            diffNote = "请选择两份不同的快照进行对比。"
            return
        }
        diff = DataFreedomV7.diff(old: old, new: new)
        diffNote = ""
        Haptics.soft()
    }

    private func restorePending() {
        guard let snap = pendingRestore else { return }
        let err = store.importJSON(snap.payload)
        pendingRestore = nil
        if let err {
            store.showToast("恢复失败：\(err)", style: .warning)
        } else {
            snapshots = DataFreedomV7.loadSnapshots()
            Haptics.success()
        }
    }

    private func txCountText(_ count: Int) -> String { "\(count) 笔流水" }

    private func dateTime(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "MM-dd HH:mm"
        return f.string(from: date)
    }
}

// MARK: - v7.0 Apple Watch 独立端 3.0 + 小组件 4.0

struct WatchEcoV7View: View {
    @Environment(LedgerStore.self) private var store
    @Environment(\.openURL) private var openURL
    @State private var copied = false

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("Watch 与小组件")
                    V7Intro(emoji: "⌚", title: "Apple Watch 3.0 + 小组件 4.0",
                            message: "手表离线记账、今日可花 complication、锁屏 / StandBy / 控制中心一键记账；全新液态玻璃小组件家族适配 iOS 26–27。",
                            gradientIndex: 2)
                    watchCard
                    widgetCard
                    setupCard
                    compatCard
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var watchCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "Apple Watch 独立端 3.0", trailingText: store.settings.liveActivityEnabled ? "实时活动已开" : "抬起手腕就能记")
                HStack(spacing: 8) {
                    V6MetricBox(title: "今日可花", value: Money.symbol(todaySafe), tint: XMColor.blue, caption: "同步到手表")
                    V6MetricBox(title: "本月支出", value: Money.symbol(monthExpense), tint: XMColor.teal, caption: "实时同步")
                    V6MetricBox(title: "今日笔数", value: "\(todayCount)", tint: XMColor.purple, caption: "离线记账")
                }
                V7TipRow(index: "1", text: "Watch 端「快速记一笔」：选分类 → 数字键盘输入金额 → 保存，离线也能记，回到 iPhone 自动同步。")
                V7TipRow(index: "2", text: "新增「今日可花」Watch complication，表盘抬腕直接看到剩余每日额度（预算 − 今日已花）。")
                V7TipRow(index: "3", text: "表盘添加方法：长按表盘 → 编辑 → 选「Ledger 今日可花」→ 旋转数码表冠选择即可。")
                V7TipRow(index: "4", text: "Watch 同步通过 WatchConnectivity 本机直连，不经过服务器；未连接时先在手表本地保存，配对后补传。")
            }
        }
    }

    private var widgetCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "小组件 4.0 家族", trailingText: "锁屏 / 待机 / 控制中心")
                V6InfoBanner(icon: "🧩", title: "四种系统级入口",
                             message: "① 锁屏「今日可花」accessoryRectangular / inline · ② StandBy 桌面时钟模式大号组件 · ③ 控制中心「一键记账」按钮 · ④ 主屏小中大号「今日账本」与「对账提醒」。",
                             color: XMColor.blue)
                HStack(spacing: 8) {
                    V7ActionChip(title: "一键记账", emoji: "➕", tint: XMColor.blue) { openHost("quick") }
                    V7ActionChip(title: "记一笔页", emoji: "✏️", tint: XMColor.teal) { openHost("add") }
                    V7ActionChip(title: "问小账", emoji: "🧠", tint: XMColor.purple) { openHost("ask") }
                }
                V7TipRow(index: "1", text: "锁屏：长按锁屏 → 自定 → 锁定屏幕 → 添加小组件 → 找到 Ledger。")
                V7TipRow(index: "2", text: "StandBy：充电横放进入待机模式 → 长按小组件 → 添加 Ledger 大号组件。")
                V7TipRow(index: "3", text: "控制中心：下拉控制中心 → 长按空白处 → 添加控制 → 选 Ledger 一键记账 / 今日可花。")
            }
        }
    }

    private var setupCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "快捷指令与 Siri 联动", trailingText: "本机 App Intents")
                V7TipRow(index: "1", text: "Siri 说「用 Ledger 记一笔 25 元午饭」，由 App Intents 在后台识别并弹出确认，无需打开 App。")
                V7TipRow(index: "2", text: "快捷指令：添加「打开 12 个月预测 / 对账中心 / 本地 AI / 年度故事 / 财务小课堂」等 v7 深链动作。")
                V7TipRow(index: "3", text: "深链格式：\(LedgerShared.deepLinkScheme)://reconcile7、://forecast7、://radar7、://invoice7、://freedom7、://story7、://class7、://vault7、://quality7。")
                V7ShareButton(title: "复制 Siri 记账口令", emoji: "🎙️",
                              text: "用 Ledger 记一笔 25 元午饭；用 Ledger 今天还能花多少")
            }
        }
    }

    private var compatCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "系统兼容", trailingText: "iOS \(UIDevice.current.systemVersion)")
                V7TipRow(index: "1", text: "支持 iOS 18 及以上，兼容到 iOS 27 / watchOS 27；iOS 26+ 自动启用 Liquid Glass 液态玻璃与端侧 Apple 智能可选增强。")
                V7TipRow(index: "2", text: "旧系统自动使用本地规则引擎与磨砂玻璃回退，不崩溃、不白屏。")
                V7TipRow(index: "3", text: "所有计费与计时均为本机免费功能，不需要付费开发者账号。")
            }
        }
    }

    private var monthExpense: Double {
        LedgerMath.monthStats(DateKey.currentYM(), txs: store.data.transactions).expense
    }

    private var todayCount: Int {
        store.data.transactions.filter { $0.date == DateKey.todayKey() }.count
    }

    private var todaySafe: Double {
        let budget = store.data.settings.totalBudget
        let todaySpent = store.data.transactions.filter { $0.date == DateKey.todayKey() && $0.type == .expense }.reduce(0) { $0 + $1.amount }
        let remain = max(0, budget - monthExpense)
        let daysLeft = max(1, DateKey.daysLeft(in: DateKey.currentYM()))
        return max(0, remain / Double(daysLeft) - todaySpent)
    }

    private func openHost(_ host: String) {
        if let url = URL(string: "\(LedgerShared.deepLinkScheme)://\(host)") {
            openURL(url)
        }
    }
}

// MARK: - v7.0 稳定性与性能「零闪退」2.0

struct QualityV7View: View {
    @Environment(LedgerStore.self) private var store
    @State private var session = CrashSessionV7()
    @State private var smokeDone: Set<Int> = []
    @State private var launchMs: Double?
    @State private var refreshedAt = Date()

    private var report: StabilityReportV7 {
        QualityV7Engine.report(data: store.data, session: session, backupsCount: store.autoBackups().count)
    }

    private var gates: [ReleaseGateV7] {
        ReleaseQualityV7.gates(data: store.data, backupsCount: store.autoBackups().count,
                               settings: store.data.settings, privacyEnabled: PrivacyVaultV7.load().enabled,
                               stabilityPassed: report.launchGatePassed)
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("零闪退 2.0")
                    V7Intro(emoji: "🛡️", title: "稳定性与性能「零闪退」2.0",
                            message: "启动会话记录、崩溃快照与修复向导、发版门禁、性能指标和 12 步冒烟清单；配合 110 项自动化回归测试守住每次发版。",
                            gradientIndex: 3)
                    statusCard
                    repairCard
                    checksCard
                    smokeCard
                    releaseCard
                    tipCard
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            reload()
        }
    }

    private var statusCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "运行体检", trailingText: dateTime(refreshedAt))
                HStack(spacing: 8) {
                    V6MetricBox(title: "稳定性分数", value: "\(report.score) \(report.grade)", tint: report.score >= 85 ? XMColor.green : (report.score >= 70 ? XMColor.orange : XMColor.red), caption: "发版门禁")
                    V6MetricBox(title: "启动次数", value: "\(report.launchCount)", tint: XMColor.blue, caption: "当前版本会话")
                    V6MetricBox(title: "启动耗时", value: launchMs.map { String(format: "%.0f ms", $0) } ?? "—", tint: XMColor.teal, caption: "进程 → 首页")
                }
                V6InfoBanner(icon: report.launchGatePassed ? "✅" : "🛠️",
                             title: report.launchGatePassed ? "发版门禁通过" : "发版门禁未通过",
                             message: report.summary,
                             color: report.launchGatePassed ? XMColor.green : XMColor.orange)
                HStack(spacing: 8) {
                    V7ActionChip(title: "重新体检", emoji: "🩺", tint: XMColor.blue) {
                        reload()
                        Haptics.soft()
                        store.showToast("已刷新体检结果", style: .success)
                    }
                    V7ActionChip(title: "查看发版清单", emoji: "📋", tint: XMColor.purple) {
                        UIPasteboard.general.string = ReleaseQualityV7.qaChecklist.joined(separator: "\n")
                        store.showToast("已复制 v7 发版验收清单", style: .success)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private var repairCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "崩溃快照与修复向导", trailingText: report.uncleanCount > 0 ? "检测到异常退出" : "启动链路正常")
                if report.uncleanCount > 0 {
                    V6InfoBanner(icon: "🚨", title: "上次可能异常退出",
                                 message: "已保存崩溃快照与上次启动时间。请优先检查首页加载、记一笔、清空示例三条路径，并按下方修复项处理。",
                                 color: XMColor.orange)
                }
                ForEach(Array(report.repairGuides.enumerated()), id: \.offset) { idx, guide in
                    V7TipRow(index: "\(idx + 1)", text: guide)
                }
            }
        }
    }

    private var checksCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "8 项稳定性门禁", trailingText: "权重合计 100")
                ForEach(report.checks) { check in
                    HStack(alignment: .top, spacing: 9) {
                        Text(check.passed ? "✅" : "⚠️").font(.system(size: 17))
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(check.title).font(XMFont.rounded(13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                                V6Tag(text: "\(check.weight) 分", color: check.passed ? XMColor.green : XMColor.orange)
                            }
                            Text(check.detail)
                                .font(.system(size: 11.8, weight: .medium))
                                .foregroundStyle(XMColor.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(9)
                    .background(Color.white.opacity(0.42), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
        }
    }

    private var smokeCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 9) {
                SectionHeader(title: "12 步冒烟清单", trailingText: "\(smokeDone.count)/\(QualityV7Engine.smokeSteps.count) 已通过")
                V6ProgressRow(title: "发版前手工验收", leading: "\(smokeDone.count)/\(QualityV7Engine.smokeSteps.count)", trailing: smokeDone.count == QualityV7Engine.smokeSteps.count ? "全部通过" : "进行中",
                              progress: Double(smokeDone.count) / Double(max(1, QualityV7Engine.smokeSteps.count)),
                              tint: smokeDone.count == QualityV7Engine.smokeSteps.count ? XMColor.green : XMColor.blue)
                ForEach(Array(QualityV7Engine.smokeSteps.enumerated()), id: \.offset) { idx, step in
                    Button {
                        if smokeDone.contains(idx) { smokeDone.remove(idx) } else { smokeDone.insert(idx) }
                        QualityV7Engine.saveSmokeDone(smokeDone)
                        Haptics.tap()
                        if smokeDone.count == QualityV7Engine.smokeSteps.count {
                            store.showToast("12 步冒烟清单全部通过 🎉", style: .success)
                        }
                    } label: {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: smokeDone.contains(idx) ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(smokeDone.contains(idx) ? XMColor.green : XMColor.textTertiary)
                            Text("\(idx + 1). \(step)")
                                .font(.system(size: 12.2, weight: .medium))
                                .foregroundStyle(smokeDone.contains(idx) ? XMColor.textSecondary : XMColor.textPrimary)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .padding(8)
                        .background((smokeDone.contains(idx) ? XMColor.green.opacity(0.08) : Color.white.opacity(0.40)), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                HStack(spacing: 8) {
                    V7ActionChip(title: "全部标记通过", emoji: "✅", tint: XMColor.green) {
                        smokeDone = Set(0..<QualityV7Engine.smokeSteps.count)
                        QualityV7Engine.saveSmokeDone(smokeDone)
                        Haptics.success()
                    }
                    V7ActionChip(title: "重置清单", emoji: "🔄", tint: XMColor.gray) {
                        smokeDone = []
                        QualityV7Engine.saveSmokeDone(smokeDone)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private var releaseCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "v7.0 发布门禁与工程清单", trailingText: "\(ReleaseQualityV7.version) (\(ReleaseQualityV7.build))")
                V6InfoBanner(icon: "🚀", title: "发布摘要", message: ReleaseQualityV7.gateSummary(gates),
                             color: gates.filter(\.isRequired).allSatisfy(\.passed) ? XMColor.green : XMColor.blue)
                ForEach(gates) { g in
                    HStack(spacing: 7) {
                        Text(g.passed ? "✅" : (g.isRequired ? "⛔️" : "⚪️")).font(.system(size: 13))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(g.title + (g.isRequired ? " · 必选" : " · 体验"))
                                .font(XMFont.rounded(12.5, weight: .bold))
                                .foregroundStyle(XMColor.textPrimary)
                            Text(g.detail).font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                        }
                        Spacer(minLength: 0)
                    }
                }
                Divider().opacity(0.35)
                Text("12 项工程 · 共 \(ReleaseQualityV7.totalAutomationTests) 项自动化回归测试")
                    .font(XMFont.rounded(13, weight: .bold))
                    .foregroundStyle(XMColor.blue)
                ForEach(ReleaseQualityV7.features) { f in
                    HStack(alignment: .top, spacing: 8) {
                        Text(f.emoji).font(.system(size: 15))
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(f.index). \(f.title)").font(XMFont.rounded(12.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                            Text(f.subtitle).font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
    }

    private var tipCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "零闪退 2.0 口径")
                V7TipRow(index: "1", text: "启动会话由 App 启动时自动记录，切后台时标记为正常退出；若上次没有正常退出标记，则生成崩溃快照与修复向导。")
                V7TipRow(index: "2", text: "启动耗时从进程内最早时间锚点记录到首页 onAppear，采用指数平滑保留最近值。")
                V7TipRow(index: "3", text: "发版门禁综合数据完整性、真实账本、自动备份、稳定性分数与启动健康；CI 同时运行 110 项单元 / 回归测试。")
            }
        }
    }

    private func reload() {
        session = QualityV7Engine.loadSession()
        smokeDone = QualityV7Engine.loadSmokeDone()
        launchMs = QualityV7Engine.metric(name: "launch_to_root_ms")
        refreshedAt = Date()
        if session.launchCount == 0 {
            session = QualityV7Engine.beginSession(version: ReleaseQualityV7.version)
        }
    }

    private func dateTime(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "MM-dd HH:mm"
        return f.string(from: date)
    }
}

// MARK: - v7.0 隐私保险箱 2.0 + 无障碍

struct PrivacyVaultV7View: View {
    @Environment(LedgerStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var config = PrivacyVaultConfigV7()
    @State private var decoyInput = ""
    @State private var decoyMessage: String?
    @State private var decoyOK = false
    @State private var loaded = false

    private var audit: PrivacyVaultAuditV7 {
        PrivacyVaultV7.audit(data: store.data, books: store.books, config: config)
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("隐私保险箱 2.0")
                    V7Intro(emoji: "🔐", title: "隐私保险箱 2.0 + 无障碍",
                            message: "诱饵密码、隐藏账本、敏感分类独立脱敏、切后台 / 截图遮罩、导出水印；全程适配 VoiceOver、动态字体与减弱动效。",
                            gradientIndex: 4)
                    switchCard
                    sensitiveCard
                    hiddenBookCard
                    decoyCard
                    auditCard
                    a11yCard
                    tipCard
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            if !loaded {
                config = PrivacyVaultV7.load()
                loaded = true
            }
        }
    }

    private var switchCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 11) {
                SectionHeader(title: "① 保护开关", trailingText: config.enabled ? "已开启" : "未开启")
                toggleRow(icon: "🔐", title: "开启隐私保险箱", detail: "敏感分类备注自动隐藏，导出自动脱敏", isOn: boolBinding(\.enabled))
                toggleRow(icon: "🫥", title: "切后台 / 截图遮罩", detail: "进入多任务或截屏后回 App 时显示隐私遮罩", isOn: boolBinding(\.screenshotBlur))
                toggleRow(icon: "💧", title: "导出自动加水印", detail: "分享图片时叠加「\(config.watermarkText)」斜向水印", isOn: boolBinding(\.exportWatermark))
                toggleRow(icon: "✂️", title: "导出时脱敏敏感分类", detail: "敏感分类流水的备注在导出副本中替换为「敏感记录」", isOn: boolBinding(\.maskInExport))
                TextField("水印文字", text: stringBinding(\.watermarkText))
                    .font(.system(size: 12.5, weight: .medium))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.58), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.72), lineWidth: 0.8))
                Text("导出脱敏示例：" + PrivacyVaultV7.redactedForExport(data: store.data, config: config).transactions.prefix(1).map { tx in PrivacyVaultV7.maskedNote(tx.note, sensitive: tx.categoryId.map { config.sensitiveCategoryIds.contains($0) } ?? false) }.joined())
                    .font(.system(size: 11.2, weight: .medium))
                    .foregroundStyle(XMColor.textTertiary)
                    .lineLimit(2)
            }
        }
    }

    private var sensitiveCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "② 敏感分类", trailingText: "已保护 \(config.sensitiveCategoryIds.count) 类")
                Text("被标记的分类在隐私保险箱开启时：首页 / 明细备注脱敏，导出文件自动隐藏备注。")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(XMColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8)], spacing: 8) {
                    ForEach(store.data.categories.filter { $0.type == .expense }) { c in
                        let selected = config.sensitiveCategoryIds.contains(c.id)
                        V6ChipButton(title: c.name, emoji: c.icon, isSelected: selected, tint: XMColor.blue) {
                            if selected { config.sensitiveCategoryIds.removeAll { $0 == c.id } }
                            else { config.sensitiveCategoryIds.append(c.id) }
                            PrivacyVaultV7.save(config)
                            Haptics.tap()
                        }
                    }
                }
            }
        }
    }

    private var hiddenBookCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "③ 隐藏账本", trailingText: config.hiddenBookId.isEmpty ? "未隐藏" : "已隐藏 1 个")
                Text("开启保险箱后，被选中的账本会从账本列表过滤掉；可以配合诱饵密码，让别人只看到日常账本。")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(XMColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Menu {
                    Button("不隐藏任何账本") { config.hiddenBookId = ""; PrivacyVaultV7.save(config) }
                    ForEach(store.books) { book in
                        Button("\(book.icon) \(book.name)") { config.hiddenBookId = book.id; PrivacyVaultV7.save(config) }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(hiddenBookLabel)
                            .font(XMFont.rounded(13, weight: .bold))
                            .foregroundStyle(XMColor.textPrimary)
                            .lineLimit(1)
                        Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(Color.white.opacity(0.62), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(Color.white.opacity(0.74), lineWidth: 0.8))
                }
                let visible = PrivacyVaultV7.visibleBooks(store.books, config: config).count
                V6Tag(text: "当前可见账本：\(visible) / \(store.books.count)", color: XMColor.teal, emoji: "📚")
            }
        }
    }

    private var decoyCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "④ 诱饵密码", trailingText: config.decoyEnabled ? "已设置" : "未设置")
                Text("诱饵密码以本地 SHA-256 哈希保存，不保存明文；忘记后重新设置即可。注意：App 主锁仍由 Face ID / 系统解锁保护，诱饵密码用于隐藏账本与迷惑访问者。")
                    .font(.system(size: 11.8, weight: .medium))
                    .foregroundStyle(XMColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                SecureField("输入 4 位以上诱饵密码", text: $decoyInput)
                    .font(.system(size: 13, weight: .medium))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(.horizontal, 11)
                    .padding(.vertical, 9)
                    .background(Color.white.opacity(0.58), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.72), lineWidth: 0.8))
                HStack(spacing: 8) {
                    V7ActionChip(title: "保存诱饵密码", emoji: "🎭", tint: XMColor.purple) {
                        let clean = decoyInput.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard clean.count >= 4 else {
                            decoyOK = false
                            decoyMessage = "诱饵密码至少 4 位。"
                            return
                        }
                        PrivacyVaultV7.setDecoyCode(clean, config: &config)
                        PrivacyVaultV7.save(config)
                        decoyInput = ""
                        decoyOK = true
                        decoyMessage = "诱饵密码已保存（本地哈希，不存明文）。"
                        Haptics.success()
                    }
                    V7ActionChip(title: "验证密码", emoji: "🔎", tint: XMColor.blue) {
                        decoyOK = PrivacyVaultV7.verifyDecoy(decoyInput, config: config)
                        decoyMessage = decoyOK ? "验证通过：这是诱饵密码。" : "验证失败：密码不匹配，或尚未设置诱饵密码。"
                        Haptics.soft()
                    }
                    V7ActionChip(title: "清除诱饵", emoji: "🧹", tint: XMColor.gray) {
                        config.decoyEnabled = false
                        config.decoyCodeHash = ""
                        PrivacyVaultV7.save(config)
                        decoyMessage = "已清除诱饵密码。"
                        decoyOK = false
                    }
                }
                if let decoyMessage {
                    V6InfoBanner(icon: decoyOK ? "✅" : "⚠️", title: "诱饵密码", message: decoyMessage, color: decoyOK ? XMColor.green : XMColor.orange)
                }
            }
        }
    }

    private var auditCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "⑤ 隐私体检", trailingText: "\(audit.score) 分 · \(audit.grade) 级")
                V6InfoBanner(icon: audit.score >= 80 ? "🛡️" : "🧭", title: "隐私防护评分 \(audit.score)", message: audit.summary,
                             color: audit.score >= 80 ? XMColor.green : XMColor.orange)
                ForEach(audit.checks) { c in
                    HStack(alignment: .top, spacing: 8) {
                        Text(c.passed ? "✅" : "⚪️").font(.system(size: 14))
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(c.emoji) \(c.title)").font(XMFont.rounded(13, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                            Text(c.detail).font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(8)
                    .background(Color.white.opacity(0.42), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                }
            }
        }
    }

    private var a11yCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 9) {
                SectionHeader(title: "无障碍适配", trailingText: "VoiceOver / 动态字体")
                V6InfoBanner(icon: "♿️", title: "当前系统辅助设置",
                             message: "动态字体：\(String(describing: dynamicTypeSize)) · 减弱动效：\(reduceMotion ? "已开启" : "未开启")。页面支持多行换行与最小缩放，按钮保留充足点击区域。",
                             color: XMColor.teal)
                V7TipRow(index: "1", text: "VoiceOver：所有图标按钮都带文字标签或 accessibilityLabel，读屏按「标题 → 说明 → 操作」顺序朗读。")
                V7TipRow(index: "2", text: "动态字体：系统调大字号后，正文自动换行、金额自适应缩放，不会截断关键数字。")
                V7TipRow(index: "3", text: "对比度：主要文字使用深蓝灰，重要标签同时带文字与颜色，不单靠颜色区分状态。")
                V7TipRow(index: "4", text: "减弱动效：开启后浮球、进度条和页面切换动效自动简化，不影响记账功能。")
            }
        }
    }

    private var tipCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "隐私保险箱 2.0 说明")
                V7TipRow(index: "1", text: "隐私保险箱是本地应用层保护，数据仍存储在本机沙盒；请同时开启 Face ID 锁屏。")
                V7TipRow(index: "2", text: "导出脱敏只影响导出副本，不改动账本原始数据；水印用于标注分享来源。")
                V7TipRow(index: "3", text: "截图遮罩覆盖多任务切换与回前台画面；iOS 系统截屏瞬间的相册图片无法被第三方 App 修改。")
            }
        }
    }

    private func boolBinding(_ keyPath: WritableKeyPath<PrivacyVaultConfigV7, Bool>) -> Binding<Bool> {
        Binding(get: { config[keyPath: keyPath] }, set: { newValue in
            config[keyPath: keyPath] = newValue
            PrivacyVaultV7.save(config)
            Haptics.tap()
        })
    }

    private func stringBinding(_ keyPath: WritableKeyPath<PrivacyVaultConfigV7, String>) -> Binding<String> {
        Binding(get: { config[keyPath: keyPath] }, set: { newValue in
            config[keyPath: keyPath] = newValue
            PrivacyVaultV7.save(config)
        })
    }

    private func toggleRow(icon: String, title: String, detail: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            HStack(alignment: .top, spacing: 9) {
                Text(icon).font(.system(size: 19))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(XMFont.rounded(13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    Text(detail).font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .tint(XMColor.blue)
    }

    private var hiddenBookLabel: String {
        if config.hiddenBookId.isEmpty { return "选择要隐藏的账本" }
        if let b = store.books.first(where: { $0.id == config.hiddenBookId }) { return "\(b.icon) \(b.name)" }
        return "已隐藏账本"
    }
}